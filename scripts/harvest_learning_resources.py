"""NEXUS Operator Worker: Automated YouTube Learning Resource Harvester.
Finds skills with fewer than 2 approved video resources, searches YouTube Data API v3
for high-signal full tutorials/courses, optionally ranks them with Gemini Flash, and
upserts into Supabase `skill_learning_resources`.

Requirements:
    SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY, YOUTUBE_API_KEY
Optional:
    GEMINI_API_KEY (for selecting the highest-quality, non-clickbait tutorial)

Usage:
    python scripts/harvest_learning_resources.py --dry-run --limit 5
"""
import argparse
import json
import os
import sys
import urllib.error
import urllib.parse
import urllib.request


def supabase_get(url: str, key: str, path: str) -> list:
    req = urllib.request.Request(
        f"{url}/rest/v1/{path}",
        headers={"apikey": key, "Authorization": f"Bearer {key}", "Accept": "application/json"},
    )
    try:
        with urllib.request.urlopen(req, timeout=20) as resp:
            return json.loads(resp.read().decode("utf-8"))
    except urllib.error.HTTPError as exc:
        detail = exc.read().decode("utf-8", errors="replace")
        raise RuntimeError(f"Supabase GET {path} failed: HTTP {exc.code} — {detail}") from exc


def supabase_insert_resource(url: str, key: str, row: dict):
    req = urllib.request.Request(
        f"{url}/rest/v1/skill_learning_resources?on_conflict=skill_id,url",
        data=json.dumps(row).encode("utf-8"),
        headers={
            "apikey": key,
            "Authorization": f"Bearer {key}",
            "Content-Type": "application/json",
            "Prefer": "resolution=ignore-duplicates",
        },
        method="POST",
    )
    with urllib.request.urlopen(req, timeout=15):
        pass


def search_youtube(api_key: str, query: str) -> list:
    params = urllib.parse.urlencode({
        "part": "snippet",
        "q": query,
        "type": "video",
        "videoDuration": "long",
        "relevanceLanguage": "en",
        "maxResults": 5,
        "key": api_key,
    })
    endpoint = f"https://www.googleapis.com/youtube/v3/search?{params}"
    with urllib.request.urlopen(endpoint, timeout=15) as resp:
        data = json.loads(resp.read().decode("utf-8"))
    items = []
    for item in data.get("items", []):
        vid = (item.get("id") or {}).get("videoId")
        snip = item.get("snippet") or {}
        if vid and snip.get("title"):
            items.append({
                "title": snip["title"],
                "channel": snip.get("channelTitle") or "YouTube",
                "url": f"https://www.youtube.com/watch?v={vid}",
                "description": snip.get("description") or "",
            })
    return items


def pick_best_video(skill_name: str, candidates: list, gemini_key: str) -> dict:
    if not candidates:
        return {}
    if not gemini_key or len(candidates) == 1:
        return {**candidates[0], "difficulty": "beginner"}

    prompt = (
        f"Select the single best educational YouTube tutorial for a university student learning '{skill_name}'.\n"
        "Prefer structured, reputable channels (e.g., freeCodeCamp, MIT, StatQuest, official docs) over clickbait.\n"
        'Return ONLY JSON: {"index": 0-based integer, "difficulty": "beginner"|"intermediate"|"advanced"}.\n\n'
        + "\n".join(
            f"[{i}] {c['title']} by {c['channel']} — {c['description'][:180]}"
            for i, c in enumerate(candidates)
        )
    )
    body = json.dumps({
        "contents": [{"parts": [{"text": prompt}]}],
        "generationConfig": {"responseMimeType": "application/json", "temperature": 0.1},
    }).encode("utf-8")
    endpoint = (
        "https://generativelanguage.googleapis.com/v1beta/models/"
        f"gemini-2.5-flash:generateContent?key={gemini_key}"
    )
    try:
        req = urllib.request.Request(endpoint, data=body, headers={"Content-Type": "application/json"}, method="POST")
        with urllib.request.urlopen(req, timeout=15) as resp:
            payload = json.loads(resp.read().decode("utf-8"))
        choice = json.loads(payload["candidates"][0]["content"]["parts"][0]["text"])
        idx = int(choice.get("index", 0))
        diff = choice.get("difficulty", "beginner")
        if diff not in ("beginner", "intermediate", "advanced"):
            diff = "beginner"
        if 0 <= idx < len(candidates):
            return {**candidates[idx], "difficulty": diff}
    except Exception:
        pass
    return {**candidates[0], "difficulty": "beginner"}


def main():
    ap = argparse.ArgumentParser(description="Harvest YouTube tutorials for under-covered NEXUS skills.")
    ap.add_argument("--dry-run", action="store_true", help="Print selected videos without writing to Supabase.")
    ap.add_argument("--limit", type=int, default=15, help="Max skills to process per run (default 15).")
    args = ap.parse_args()

    sb_url = os.environ.get("SUPABASE_URL", "").strip()
    sb_key = os.environ.get("SUPABASE_SERVICE_ROLE_KEY", "").strip()
    yt_key = os.environ.get("YOUTUBE_API_KEY", "").strip()
    gemini_key = os.environ.get("GEMINI_API_KEY", "").strip()

    if not sb_url or not sb_key:
        sys.exit("Error: SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY are required.")
    if not yt_key:
        sys.exit("Error: YOUTUBE_API_KEY is required.")

    skills = supabase_get(sb_url, sb_key, "skills?select=id,name,slug")
    try:
        resources = supabase_get(
            sb_url, sb_key, "skill_learning_resources?select=skill_id,resource_type&is_approved=eq.true"
        )
    except RuntimeError:
        # Fallback if Sprint 4 migration (is_approved column) has not been applied yet
        resources = supabase_get(
            sb_url, sb_key, "skill_learning_resources?select=skill_id,resource_type"
        )

    video_counts = {}
    for r in resources:
        if r.get("resource_type") == "video":
            video_counts[r["skill_id"]] = video_counts.get(r["skill_id"], 0) + 1

    under_covered = [s for s in skills if video_counts.get(s["id"], 0) < 2][: args.limit]
    print(f"Found {len(under_covered)} skills with < 2 video resources (processing up to {args.limit}).")

    added = 0
    for s in under_covered:
        candidates = search_youtube(yt_key, f"{s['name']} full course tutorial")
        best = pick_best_video(s["name"], candidates, gemini_key)
        if not best:
            continue
        row = {
            "skill_id": s["id"],
            "resource_type": "video",
            "title": best["title"][:200],
            "url": best["url"],
            "provider": f"YouTube ({best['channel'][:60]})",
            "estimated_hours": 2.5,
            "difficulty": best.get("difficulty", "beginner"),
            "is_approved": True,
        }
        if args.dry_run:
            print(f"[DRY RUN] {s['name']} ({row['difficulty']}): {row['title']} -> {row['url']}")
        else:
            supabase_insert_resource(sb_url, sb_key, row)
            print(f"[Added] {s['name']}: {row['title']}")
        added += 1

    print(f"Done. Processed {added} resources.")


if __name__ == "__main__":
    main()
