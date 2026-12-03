"""Operator-only public-feed worker. Never import into the website.
Required: SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY in the CI secret store.
Optional: GEMINI_API_KEY for LLM-assisted skill, career, and department tagging.
Use --dry-run to validate feeds without any database mutation.
"""
import csv
import email.utils
import hashlib
import json
import os
import sys
import urllib.error
import urllib.request
from datetime import datetime, timedelta, timezone
from pathlib import Path
from urllib.parse import urlsplit

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "app"))
import sources  # noqa: E402
import tagger   # noqa: E402


def csv_rows(name):
    with (ROOT / "data" / name).open(encoding="utf-8", newline="") as f:
        return list(csv.DictReader(f))


def _parse_posted_at(raw):
    if not raw:
        return None
    s = str(raw).strip()
    try:
        dt = datetime.fromisoformat(s.replace("Z", "+00:00"))
    except ValueError:
        try:
            dt = email.utils.parsedate_to_datetime(s)
        except (TypeError, ValueError):
            return None
    if dt.tzinfo is None:
        dt = dt.replace(tzinfo=timezone.utc)
    return dt


def valid_post(p):
    try:
        url = urlsplit(str(p.get("url") or ""))
        if url.scheme != "https" or not url.hostname or url.username or url.password:
            return False
        if not p.get("external_id") or not p.get("title") or not p.get("organization"):
            return False
        if p.get("deadline"):
            if datetime.fromisoformat(str(p["deadline"])[:10]).date() < datetime.now(timezone.utc).date():
                return False
        if p.get("posted_at"):
            published = _parse_posted_at(p["posted_at"])
            if published is None:
                p["posted_at"] = None
            else:
                p["posted_at"] = published.isoformat()
                if published < datetime.now(timezone.utc) - timedelta(days=30):
                    return False
        return True
    except (TypeError, ValueError, OverflowError):
        return False


def llm_enrich_post(post, valid_skills, valid_careers, gemini_key):
    """Best-effort Gemini Flash enrichment for skill, career, and department tags."""
    if not gemini_key:
        return None
    prompt = (
        "You are an academic & career opportunity tagger for Nigerian university students.\n"
        "Given the opportunity below, return ONLY valid JSON with keys:\n"
        '  "skills": array of 1 to 6 matching slugs from the allowed list,\n'
        '  "careers": array of 1 to 3 matching slugs from the allowed careers list,\n'
        '  "departments": array of 0 to 4 relevant university department names (e.g. "Mechanical Engineering", "Computer Science", "Biochemistry", "Statistics").\n\n'
        f"Allowed skill slugs: {', '.join(sorted(valid_skills))}\n"
        f"Allowed career slugs: {', '.join(sorted(valid_careers))}\n\n"
        f"Title: {post.get('title', '')}\n"
        f"Category: {post.get('category', '')}\n"
        f"Description: {(post.get('description') or '')[:1200]}"
    )
    body = json.dumps({
        "contents": [{"parts": [{"text": prompt}]}],
        "generationConfig": {"responseMimeType": "application/json", "temperature": 0.1},
    }).encode("utf-8")
    endpoint = (
        "https://generativelanguage.googleapis.com/v1beta/models/"
        f"gemini-2.5-flash:generateContent?key={gemini_key}"
    )
    req = urllib.request.Request(
        endpoint,
        data=body,
        headers={"Content-Type": "application/json"},
        method="POST",
    )
    try:
        with urllib.request.urlopen(req, timeout=15) as resp:
            payload = json.loads(resp.read().decode("utf-8"))
        text = payload["candidates"][0]["content"]["parts"][0]["text"]
        parsed = json.loads(text)
        skills = [s for s in (parsed.get("skills") or []) if s in valid_skills][:6]
        careers = [c for c in (parsed.get("careers") or []) if c in valid_careers][:3]
        depts = [str(d).strip() for d in (parsed.get("departments") or []) if str(d).strip()][:4]
        return {"skills": skills, "careers": careers, "departments": depts}
    except Exception:
        return None


def collect():
    skills = [{"slug": r["slug"], "name": r["skill"]} for r in csv_rows("skill_taxonomy.csv")]
    valid_skill_slugs = {r["slug"] for r in skills}
    careers_rows = csv_rows("careers.csv")
    valid_career_slugs = {r["slug"] for r in careers_rows}
    index = tagger.build_skill_index(skills, csv_rows("skill_aliases.csv"))
    required = {}
    for r in csv_rows("career_skills.csv"):
        required.setdefault(r["career_slug"], []).append(
            {"skill_slug": r["skill_slug"], "weight": int(r["weight"])}
        )

    gemini_key = os.environ.get("GEMINI_API_KEY", "").strip()
    llm_budget = 40  # bound per-run LLM calls to stay fast and within free-tier quotas

    posts = []
    seen_urls = set()
    for cls in sources.DEFAULT_ADAPTERS:
        adapter = cls()
        if adapter.name == "sample":
            continue
        try:
            fetched = adapter.fetch()
        except Exception as exc:
            print(adapter.name + ": " + type(exc).__name__)
            continue

        for p in fetched:
            if not valid_post(p):
                continue
            canonical = p["url"].split("#", 1)[0].rstrip("/")
            if canonical in seen_urls:
                continue

            tags = tagger.tag_skills(p["title"], p.get("description"), index)
            career_tags = list(tagger.infer_careers(tags, required))
            dept_tags = []

            # Use LLM enrichment for RSS/non-keyword postings or to add department targeting
            if gemini_key and llm_budget > 0 and (adapter.name == "rss" or len(tags) < 2):
                llm_budget -= 1
                enriched = llm_enrich_post(p, valid_skill_slugs, valid_career_slugs, gemini_key)
                if enriched:
                    for s_slug in enriched["skills"]:
                        tags.setdefault(s_slug, 2)
                    if not career_tags:
                        career_tags = enriched["careers"]
                    dept_tags = enriched["departments"]

            min_tags = 1 if adapter.name == "rss" else 2
            if len(tags) < min_tags:
                continue

            seen_urls.add(canonical)
            p["external_id"] = str(p["external_id"])
            p["slug"] = "feed-" + hashlib.sha256((p["source"] + ":" + p["external_id"]).encode()).hexdigest()[:24]
            p["skill_tags"] = [{"slug": s, "weight": w} for s, w in tags.items()]
            p["career_tags"] = career_tags
            p["department_tags"] = dept_tags
            posts.append(p)

        print(adapter.name + ": " + str(len(fetched)) + " fetched")
    return posts[:500]


if __name__ == "__main__":
    posts = collect()
    if not posts:
        raise SystemExit("No listings fetched. Existing data was not changed.")
    if "--dry-run" in sys.argv:
        print(str(len(posts)) + " tagged listings ready; no writes.")
        raise SystemExit(0)

    url = os.environ["SUPABASE_URL"]
    key = os.environ["SUPABASE_SERVICE_ROLE_KEY"]
    if not url.startswith("https://"):
        raise SystemExit("HTTPS required")

    req = urllib.request.Request(
        url + "/rest/v1/rpc/sync_feed_opportunities",
        data=json.dumps({"postings": posts}).encode(),
        headers={
            "apikey": key,
            "Authorization": "Bearer " + key,
            "Content-Type": "application/json",
        },
        method="POST",
    )
    try:
        with urllib.request.urlopen(req, timeout=60) as response:
            print("Synchronized listings:", json.load(response))
    except urllib.error.HTTPError as exc:
        detail = exc.read().decode("utf-8", errors="replace")
        raise SystemExit(f"Feed sync failed: HTTP {exc.code} — {detail}")
    except Exception as exc:
        raise SystemExit("Feed sync failed: " + type(exc).__name__)
