"""
NEXUS Operator Worker: Personalized Opportunity Digest Dispatcher.
Calculates high-affinity opportunity matches for consented students and sends
a tailored weekly digest via the Resend API.

Requirements:
    SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY, RESEND_API_KEY in environment.

Usage:
    python scripts/send_matched_digests.py --dry-run
    python scripts/send_matched_digests.py --test-email student@example.com
    python scripts/send_matched_digests.py --limit 50
"""
import argparse
import json
import math
import os
import sys
import time
import urllib.request
from datetime import datetime, timezone
from pathlib import Path

# Python ties-to-even rounding mirroring intelligence.ts & pilot Python
def round_even(n: float) -> int:
    f = math.floor(n)
    return f if (n - f == 0.5 and f % 2 == 0) else round(n)


def fetch_supabase(url: str, key: str, table: str, params: str = "select=*") -> list:
    endpoint = f"{url}/rest/v1/{table}?{params}"
    req = urllib.request.Request(
        endpoint,
        headers={
            "apikey": key,
            "Authorization": f"Bearer {key}",
            "Accept": "application/json",
        },
    )
    with urllib.request.urlopen(req, timeout=30) as resp:
        return json.loads(resp.read().decode("utf-8"))


def log_event(url: str, key: str, user_id: str, event_type: str, metadata: dict):
    try:
        endpoint = f"{url}/rest/v1/events"
        data = json.dumps({
            "student_id": user_id,
            "event_type": event_type,
            "metadata": metadata,
            "created_at": datetime.now(timezone.utc).isoformat(),
        }).encode("utf-8")
        req = urllib.request.Request(
            endpoint,
            data=data,
            headers={
                "apikey": key,
                "Authorization": f"Bearer {key}",
                "Content-Type": "application/json",
            },
            method="POST",
        )
        with urllib.request.urlopen(req, timeout=10):
            pass
    except Exception as e:
        print(f"  [Warn] Failed to log event for {user_id}: {e}")


def score_student_opportunity(
    student: dict,
    student_ranks: dict,  # {skill_slug: rank}
    opp: dict,
    opp_skills: list,     # list of {slug, name, weight}
    opp_careers: list,    # list of career slugs
    opp_depts: list,      # list of department_ids
    target_career_slug: str,
) -> dict:
    total_weight = sum(s.get("weight", 1) for s in opp_skills)
    matched_skills = [
        s for s in opp_skills if student_ranks.get(s["slug"], 0) >= 1
    ]
    matched_weight = sum(s.get("weight", 1) for s in matched_skills)
    ratio = (matched_weight / total_weight) if total_weight > 0 else 0.0

    level = student.get("level")
    dept_id = student.get("department_id")
    min_lvl = opp.get("min_level")
    max_lvl = opp.get("max_level")

    eligible = (
        (min_lvl is None or (level is not None and level >= min_lvl)) and
        (max_lvl is None or (level is not None and level <= max_lvl)) and
        (not opp_depts or (dept_id is not None and dept_id in opp_depts))
    )

    if not opp_careers:
        alignment = 0.5
    else:
        alignment = 1.0 if (target_career_slug and target_career_slug in opp_careers) else 0.0

    match_score = round_even(100.0 * (0.65 * ratio + 0.2 * alignment + 0.15 * float(eligible)))
    coverage = round_even(ratio * 100.0)

    return {
        "score": match_score,
        "coverage": coverage,
        "eligible": eligible,
        "matched_skills": sorted(matched_skills, key=lambda x: -x.get("weight", 1)),
    }


def generate_digest_html(student: dict, dept_name: str, career_name: str, top_matches: list) -> str:
    first_name = (student.get("full_name") or "Scholar").strip().split()[0]
    opportunity_cards = ""
    for item in top_matches:
        opp = item["opportunity"]
        res = item["result"]
        cat_badge = (opp.get("category") or "opportunity").upper()
        remote_badge = "🌐 Remote" if opp.get("is_remote") else (opp.get("location") or "Nigeria")
        org = opp.get("organization") or "Partner Organization"
        url = opp.get("url") or "https://nexus-futminna.vercel.app/app"

        skill_chips = "".join(
            f'<span style="display:inline-block;background:#f0fdf4;color:#166534;border:1px solid #bbf7d0;'
            f'font-size:11px;font-weight:600;padding:2px 8px;border-radius:12px;margin:2px;">{s["name"]}</span>'
            for s in res["matched_skills"][:4]
        )

        opportunity_cards += f"""
        <div style="background:#ffffff;border:1px solid #e2e8f0;border-radius:10px;padding:18px;margin-bottom:16px;">
          <div style="display:flex;justify-content:space-between;align-items:flex-start;margin-bottom:8px;">
            <span style="background:#ecfdf5;color:#047857;font-weight:700;font-size:12px;padding:3px 10px;border-radius:6px;border:1px solid #a7f3d0;">
              ⚡ {res['score']}% MATCH
            </span>
            <span style="font-size:12px;color:#64748b;">{cat_badge} • {remote_badge}</span>
          </div>
          <h3 style="margin:0 0 4px 0;font-size:17px;color:#0f172a;line-height:1.3;">{opp['title']}</h3>
          <p style="margin:0 0 10px 0;font-size:13px;color:#475569;font-weight:500;">{org}</p>
          <div style="margin-bottom:14px;">{skill_chips}</div>
          <a href="{url}" target="_blank" style="display:inline-block;background:#059669;color:#ffffff;text-decoration:none;font-weight:600;font-size:13px;padding:8px 16px;border-radius:6px;">
            View Details & Apply →
          </a>
        </div>
        """

    dept_display = student.get("custom_department") or dept_name or "Engineering & Sciences"

    return f"""<!DOCTYPE html>
<html>
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>Your Weekly NEXUS Matches</title>
</head>
<body style="font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,Helvetica,Arial,sans-serif;background:#f8fafc;color:#1e293b;margin:0;padding:24px 12px;">
  <div style="max-width:580px;margin:0 auto;background:#ffffff;border:1px solid #cbd5e1;border-radius:12px;overflow:hidden;box-shadow:0 4px 6px -1px rgba(0,0,0,0.05);">
    
    <!-- Brand Header -->
    <div style="background:#064e3b;padding:24px 28px;text-align:left;border-bottom:3px solid #10b981;">
      <h1 style="margin:0;color:#ffffff;font-size:22px;letter-spacing:-0.5px;">NEXUS <span style="font-size:13px;font-weight:400;color:#a7f3d0;margin-left:8px;">FUTMinna Career Engine</span></h1>
    </div>

    <!-- Personal Intro -->
    <div style="padding:28px 28px 12px 28px;">
      <p style="font-size:16px;line-height:1.5;margin:0 0 12px 0;">Hello <b>{first_name}</b>,</p>
      <p style="font-size:14px;line-height:1.6;color:#475569;margin:0 0 20px 0;">
        Based on your background in <b>{dept_display}</b> and your pathway toward <b>{career_name}</b>, we analyzed the latest industry postings and matched your profile against live skill requirements.
      </p>
      <h2 style="font-size:14px;text-transform:uppercase;letter-spacing:0.8px;color:#059669;margin:0 0 16px 0;">Top Curated Matches For You This Week:</h2>
    </div>

    <!-- Opportunities List -->
    <div style="padding:0 28px 16px 28px;">
      {opportunity_cards}
    </div>

    <!-- Growth Callout -->
    <div style="margin:0 28px 24px 28px;background:#f0fdf4;border:1px dashed #86efac;border-radius:8px;padding:16px;">
      <p style="margin:0;font-size:13px;color:#166534;line-height:1.5;">
        💡 <b>Pro-Tip:</b> Update your skill ratings in your NEXUS profile anytime you complete a project or online course to automatically unlock higher opportunity match scores.
      </p>
    </div>

    <!-- Footer -->
    <div style="background:#f1f5f9;padding:20px 28px;text-align:center;border-top:1px solid #e2e8f0;font-size:12px;color:#64748b;line-height:1.6;">
      <p style="margin:0 0 8px 0;">Sent by <b>NEXUS Student Intelligence</b> — DSN FUTMinna Chapter.</p>
      <p style="margin:0;">You are receiving this personalized digest because you gave voluntary consent. You can pause notifications in your Settings dashboard.</p>
    </div>
  </div>
</body>
</html>
"""


def send_resend_email(api_key: str, from_addr: str, to_addr: str, subject: str, html: str) -> dict:
    url = "https://api.resend.com/emails"
    payload = json.dumps({
        "from": from_addr,
        "to": [to_addr],
        "subject": subject,
        "html": html,
    }).encode("utf-8")

    req = urllib.request.Request(
        url,
        data=payload,
        headers={
            "Authorization": f"Bearer {api_key}",
            "Content-Type": "application/json",
            "User-Agent": "NEXUS-Digest-Worker/1.0",
        },
        method="POST",
    )
    with urllib.request.urlopen(req, timeout=15) as resp:
        return json.loads(resp.read().decode("utf-8"))


def main():
    parser = argparse.ArgumentParser(description="Send weekly tailored opportunity digest to students.")
    parser.add_argument("--dry-run", action="store_true", help="Calculate matches and print summary without sending emails.")
    parser.add_argument("--test-email", type=str, help="Only send a single test email to this address.")
    parser.add_argument("--limit", type=int, default=50, help="Maximum emails to send in this run (default 50).")
    parser.add_argument("--min-score", type=int, default=40, help="Minimum score percentage to include (default 40).")
    args = parser.parse_args()

    supabase_url = os.environ.get("SUPABASE_URL")
    supabase_key = os.environ.get("SUPABASE_SERVICE_ROLE_KEY")
    resend_key = os.environ.get("RESEND_API_KEY")
    from_email = os.environ.get("RESEND_FROM_EMAIL", "NEXUS <onboarding@resend.dev>")

    if not supabase_url or not supabase_key:
        sys.exit("Error: SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY must be set in environment.")

    if not args.dry_run and not resend_key:
        sys.exit("Error: RESEND_API_KEY must be set in environment (or use --dry-run).")

    print("Loading data from Supabase...")
    students = fetch_supabase(supabase_url, supabase_key, "profiles", "select=*&role=eq.student&data_consent=eq.true")
    skills = fetch_supabase(supabase_url, supabase_key, "skills")
    careers = fetch_supabase(supabase_url, supabase_key, "careers")
    departments = fetch_supabase(supabase_url, supabase_key, "departments")
    opportunities = fetch_supabase(supabase_url, supabase_key, "opportunities", "select=*&is_active=eq.true")

    opp_skills_rows = fetch_supabase(supabase_url, supabase_key, "opportunity_skills")
    opp_careers_rows = fetch_supabase(supabase_url, supabase_key, "opportunity_careers")
    opp_depts_rows = fetch_supabase(supabase_url, supabase_key, "opportunity_departments")
    student_skills_rows = fetch_supabase(supabase_url, supabase_key, "student_skills")

    skill_by_id = {s["id"]: s for s in skills}
    career_by_id = {c["id"]: c for c in careers}
    dept_by_id = {d["id"]: d for d in departments}

    # Group opportunity links
    opp_skills_map = {}
    for r in opp_skills_rows:
        oid = r["opportunity_id"]
        s = skill_by_id.get(r["skill_id"])
        if s:
            opp_skills_map.setdefault(oid, []).append({
                "slug": s["slug"],
                "name": s["name"],
                "weight": r.get("weight", 1),
            })

    opp_careers_map = {}
    for r in opp_careers_rows:
        oid = r["opportunity_id"]
        c = career_by_id.get(r["career_id"])
        if c:
            opp_careers_map.setdefault(oid, []).append(c["slug"])

    opp_depts_map = {}
    for r in opp_depts_rows:
        oid = r["opportunity_id"]
        opp_depts_map.setdefault(oid, []).append(r["department_id"])

    # Group student skills
    student_skills_map = {}
    for r in student_skills_rows:
        sid = r["student_id"]
        s = skill_by_id.get(r["skill_id"])
        if s:
            student_skills_map.setdefault(sid, {})[s["slug"]] = r.get("proficiency_rank", 0)

    print(f"Loaded {len(students)} consented students and {len(opportunities)} active opportunities.")
    sent_count = 0

    for student in students:
        if sent_count >= args.limit:
            print(f"Reached execution limit of {args.limit} emails.")
            break

        email = student.get("email")
        if not email:
            continue

        if args.test_email and email.lower() != args.test_email.lower():
            continue

        target_career = career_by_id.get(student.get("target_career_id"))
        career_slug = target_career["slug"] if target_career else ""
        career_name = target_career["name"] if target_career else "General Tech & Engineering"

        dept = dept_by_id.get(student.get("department_id"))
        dept_name = dept["name"] if dept else "FUTMinna"

        ranks = student_skills_map.get(student["id"], {})

        # Score opportunities
        scored = []
        for opp in opportunities:
            oid = opp["id"]
            res = score_student_opportunity(
                student=student,
                student_ranks=ranks,
                opp=opp,
                opp_skills=opp_skills_map.get(oid, []),
                opp_careers=opp_careers_map.get(oid, []),
                opp_depts=opp_depts_map.get(oid, []),
                target_career_slug=career_slug,
            )
            if res["score"] >= args.min_score:
                scored.append({"opportunity": opp, "result": res})

        scored.sort(key=lambda x: -x["result"]["score"])
        top_matches = scored[:3]

        if not top_matches:
            continue

        html = generate_digest_html(student, dept_name, career_name, top_matches)
        subject = f"🎯 Top {len(top_matches)} Opportunities For You This Week — NEXUS"

        if args.dry_run:
            print(f"[DRY RUN] Would send to: {student.get('full_name')} <{email}>")
            print(f"  Target: {career_name} | Dept: {dept_name}")
            for m in top_matches:
                print(f"  * {m['result']['score']}% match: {m['opportunity']['title']} ({m['opportunity'].get('organization')})")
            sent_count += 1
            continue

        try:
            res = send_resend_email(resend_key, from_email, email, subject, html)
            print(f"  [Sent] Delivered to {email} (ID: {res.get('id')})")
            log_event(supabase_url, supabase_key, student["id"], "digest_email_sent", {
                "matches_count": len(top_matches),
                "top_score": top_matches[0]["result"]["score"],
                "resend_id": res.get("id"),
            })
            sent_count += 1
            time.sleep(0.2)  # courteous pacing
        except Exception as e:
            print(f"  [Error] Failed sending to {email}: {e}")

    print(f"\nDone. Processed {sent_count} digests.")


if __name__ == "__main__":
    main()
