import { notFound } from "next/navigation";
import Link from "next/link";
import { session } from "@/lib/data";
import { PageHeading } from "@/components/page-heading";
import { ActionForm } from "@/components/form";
import {
  reviewFeedback,
  publishOpportunity,
  reviewLearningResource,
} from "@/app/app/actions";
export default async function Admin({
  searchParams,
}: {
  searchParams: Promise<{ status?: string; category?: string }>;
}) {
  const { db, profile } = await session();
  if (profile.role !== "admin") notFound();
  const q = await searchParams;
  let query = db
    .from("feedback_requests")
    .select("*")
    .order("created_at", { ascending: false })
    .limit(100);
  if (["new", "reviewing", "resolved"].includes(q.status || ""))
    query = query.eq("status", q.status!);
  if (q.category) query = query.eq("category", q.category);
  const { data: reports, error } = await query;
  const { data: notes } = await db
    .from("feedback_notes")
    .select("*")
    .order("created_at", { ascending: false })
    .limit(500);

  const { data: metrics } = await db.rpc("admin_metrics");
  const m = (metrics ?? {}) as Record<string, number>;
  const { data: telemetryData } = await db.rpc("admin_telemetry");
  const t = (telemetryData ?? {}) as {
    departments?: { name: string; students: number }[];
    careers?: { name: string; students: number }[];
    skill_deficits?: { skill: string; slug: string; students_with_gap: number }[];
    completions_total?: number;
    recent_completions?: {
      student_name: string;
      skill_name: string;
      achieved_rank: number;
      proof_url: string | null;
      created_at: string;
    }[];
    digest_sent_count?: number;
    recent_events?: {
      student_name: string;
      event_type: string;
      created_at: string;
    }[];
  };
  const { count: oppCount } = await db
    .from("opportunities")
    .select("*", { count: "exact", head: true });
  const { count: openCount } = await db
    .from("feedback_requests")
    .select("*", { count: "exact", head: true })
    .neq("status", "resolved");
  const { data: pendingResources } = await db
    .from("skill_learning_resources")
    .select("id, title, url, resource_type, provider, difficulty")
    .eq("is_approved", false)
    .order("created_at", { ascending: false })
    .limit(20);

  return (
    <>
      <PageHeading
        eyebrow="PLATFORM ADMINISTRATION"
        title="Listen. Learn. Improve."
        description="Monitor system activity, student onboarding, and review student feedback in real time."
      >
        <Link className="button secondary" href="/app/admin/export">
          Export feedback CSV ↓
        </Link>
      </PageHeading>

      <div className="stats">
        <div>
          <span>
            <b>{m.students ?? 0}</b> registered students
          </span>
        </div>
        <div>
          <span>
            <b>{m.onboarded ?? 0}</b> completed onboarding
          </span>
        </div>
        <div>
          <span>
            <b>{m.consented ?? 0}</b> personalization on
          </span>
        </div>
        <div><span><b>{m.feedback_responses ?? 0}</b> tester responses</span></div>
        <div><span><b>{m.clarity_change ?? "—"}</b> average clarity change</span></div>
        <div><span><b>{m.nps ?? "—"}</b> recommendation score</span></div>
        <div>
          <span>
            <b>{oppCount ?? 0}</b> active opportunities
          </span>
        </div>
        <div>
          <span>
            <b>{openCount ?? 0}</b> open feedback issues
          </span>
        </div>
        <div>
          <span>
            <b>{t.completions_total ?? 0}</b> verified skill completions
          </span>
        </div>
        <div>
          <span>
            <b>{t.digest_sent_count ?? 0}</b> matched digests sent
          </span>
        </div>
        <div>
          <span>
            <b>{reports?.length ?? 0}</b> total reports in view
          </span>
        </div>
      </div>

      <div className="section-heading">
        <h2>Real-time platform telemetry</h2>
        <span>Live student progression, deficits, and activity</span>
      </div>
      <div
        style={{
          display: "grid",
          gridTemplateColumns: "repeat(auto-fit, minmax(280px, 1fr))",
          gap: "1rem",
          marginBottom: "2rem",
        }}
      >
        <section className="card" style={{ padding: "1.25rem" }}>
          <span className="eyebrow">SKILL DEFICIT HEATMAP</span>
          <h3 style={{ margin: "0.25rem 0 0.75rem" }}>Top campus bottlenecks</h3>
          {t.skill_deficits?.length ? (
            <ul style={{ listStyle: "none", padding: 0, margin: 0, display: "grid", gap: "0.5rem" }}>
              {t.skill_deficits.map((s) => (
                <li
                  key={s.slug}
                  style={{ display: "flex", justifyContent: "space-between", fontSize: "0.92rem" }}
                >
                  <span>{s.skill}</span>
                  <b>{s.students_with_gap} need this</b>
                </li>
              ))}
            </ul>
          ) : (
            <p className="fine-print">No skill deficit data yet.</p>
          )}
        </section>

        <section className="card" style={{ padding: "1.25rem" }}>
          <span className="eyebrow">ACADEMIC REACH</span>
          <h3 style={{ margin: "0.25rem 0 0.75rem" }}>Top departments</h3>
          {t.departments?.length ? (
            <ul style={{ listStyle: "none", padding: 0, margin: 0, display: "grid", gap: "0.5rem" }}>
              {t.departments.map((d) => (
                <li
                  key={d.name}
                  style={{ display: "flex", justifyContent: "space-between", fontSize: "0.92rem" }}
                >
                  <span>{d.name}</span>
                  <b>{d.students}</b>
                </li>
              ))}
            </ul>
          ) : (
            <p className="fine-print">No department registrations yet.</p>
          )}
        </section>

        <section className="card" style={{ padding: "1.25rem" }}>
          <span className="eyebrow">CAREER DIRECTION</span>
          <h3 style={{ margin: "0.25rem 0 0.75rem" }}>Target pathways</h3>
          {t.careers?.length ? (
            <ul style={{ listStyle: "none", padding: 0, margin: 0, display: "grid", gap: "0.5rem" }}>
              {t.careers.map((c) => (
                <li
                  key={c.name}
                  style={{ display: "flex", justifyContent: "space-between", fontSize: "0.92rem" }}
                >
                  <span>{c.name}</span>
                  <b>{c.students}</b>
                </li>
              ))}
            </ul>
          ) : (
            <p className="fine-print">No career selections yet.</p>
          )}
        </section>

        <section className="card" style={{ padding: "1.25rem" }}>
          <span className="eyebrow">LIVE PROGRESS</span>
          <h3 style={{ margin: "0.25rem 0 0.75rem" }}>Recent skill completions</h3>
          {t.recent_completions?.length ? (
            <ul style={{ listStyle: "none", padding: 0, margin: 0, display: "grid", gap: "0.6rem" }}>
              {t.recent_completions.map((c, idx) => (
                <li key={idx} style={{ fontSize: "0.9rem" }}>
                  <div>
                    <b>{c.student_name}</b> completed <b>{c.skill_name}</b> (Rank {c.achieved_rank})
                  </div>
                  <div className="fine-print">
                    {new Date(c.created_at).toLocaleDateString("en-GB")}
                    {c.proof_url ? (
                      <>
                        {" · "}
                        <a href={c.proof_url} target="_blank" rel="noopener noreferrer">
                          Proof ↗
                        </a>
                      </>
                    ) : null}
                  </div>
                </li>
              ))}
            </ul>
          ) : (
            <p className="fine-print">No learning module completions yet.</p>
          )}
        </section>

        <section className="card" style={{ padding: "1.25rem" }}>
          <span className="eyebrow">REAL-TIME STREAM</span>
          <h3 style={{ margin: "0.25rem 0 0.75rem" }}>Recent student events</h3>
          {t.recent_events?.length ? (
            <ul style={{ listStyle: "none", padding: 0, margin: 0, display: "grid", gap: "0.5rem" }}>
              {t.recent_events.map((e, idx) => (
                <li
                  key={idx}
                  style={{ display: "flex", justifyContent: "space-between", gap: "0.5rem", fontSize: "0.88rem" }}
                >
                  <span>
                    <b>{e.student_name}</b> · {e.event_type}
                  </span>
                  <span className="fine-print">
                    {new Date(e.created_at).toLocaleDateString("en-GB")}
                  </span>
                </li>
              ))}
            </ul>
          ) : (
            <p className="fine-print">No recent events logged.</p>
          )}
        </section>
      </div>
      <div className="section-heading">
        <h2>Publish a new opportunity</h2>
        <span>Paste a job, internship, or scholarship blurb — skills auto-tag</span>
      </div>
      <section className="card form-card" style={{ marginBottom: "2rem" }}>
        <ActionForm action={publishOpportunity} label="Auto-tag & publish opportunity →">
          <div className="form-grid">
            <label>
              Apply / Info URL (required)
              <input name="url" type="url" required placeholder="https://..." />
            </label>
            <label>
              Title (optional — auto-extracted if blank)
              <input name="title" maxLength={160} placeholder="e.g. Hardware IoT Intern" />
            </label>
            <label>
              Organization (optional)
              <input name="organization" maxLength={120} placeholder="e.g. SmartGrid Africa" />
            </label>
            <label>
              Category
              <select name="category" defaultValue="internship">
                <option value="internship">Internship</option>
                <option value="fellowship">Fellowship</option>
                <option value="scholarship">Scholarship</option>
                <option value="hackathon">Hackathon</option>
                <option value="training">Training</option>
                <option value="job">Entry-level Job</option>
              </select>
            </label>
            <label>
              Location
              <input name="location" maxLength={100} placeholder="Nigeria / Remote" />
            </label>
            <label>
              Deadline (optional)
              <input name="deadline" type="date" />
            </label>
          </div>
          <label>
            Opportunity description / WhatsApp or LinkedIn blurb
            <textarea
              name="raw_text"
              rows={4}
              maxLength={4000}
              placeholder="Paste the announcement text here. NEXUS extracts skills and careers automatically."
            />
          </label>
        </ActionForm>
      </section>

      {pendingResources && pendingResources.length > 0 && (
        <>
          <div className="section-heading">
            <h2>Pending community learning resources</h2>
            <span>{pendingResources.length} waiting for review</span>
          </div>
          <div style={{ display: "grid", gap: "0.75rem", marginBottom: "2rem" }}>
            {pendingResources.map((r) => (
              <section className="card" key={r.id} style={{ padding: "1rem" }}>
                <div style={{ display: "flex", justifyContent: "space-between", flexWrap: "wrap", gap: "0.5rem" }}>
                  <div>
                    <span className="eyebrow">
                      {r.resource_type} · {r.difficulty} · {r.provider}
                    </span>
                    <h3 style={{ margin: "0.2rem 0" }}>{r.title}</h3>
                    <a href={r.url} target="_blank" rel="noopener noreferrer" className="fine-print">
                      {r.url} ↗
                    </a>
                  </div>
                  <div style={{ display: "flex", gap: "0.5rem", alignItems: "center" }}>
                    <ActionForm action={reviewLearningResource} label="Approve ✓">
                      <input type="hidden" name="resource_id" value={r.id} />
                      <input type="hidden" name="approve" value="true" />
                    </ActionForm>
                    <ActionForm action={reviewLearningResource} label="Reject">
                      <input type="hidden" name="resource_id" value={r.id} />
                      <input type="hidden" name="approve" value="false" />
                    </ActionForm>
                  </div>
                </div>
              </section>
            ))}
          </div>
        </>
      )}

      <form className="filters">
        <label>
          Status
          <select name="status" defaultValue={q.status || ""}>
            <option value="">All statuses</option>
            <option>new</option>
            <option>reviewing</option>
            <option>resolved</option>
          </select>
        </label>
        <label>
          Category
          <select name="category" defaultValue={q.category || ""}>
            <option value="">All categories</option>
            {["problem", "idea", "experience", "account"].map((c) => (
              <option key={c}>{c}</option>
            ))}
          </select>
        </label>
        <button>Filter reports</button>
      </form>
      {error && (
        <p className="notice error">
          Could not load feedback. Check that the web migration is applied.
        </p>
      )}
      {reports?.length
        ? reports.map((r) => (
            <section className="card form-card" key={r.id}>
              <div className="section-heading">
                <span className="eyebrow">
                  {r.category} ·{" "}
                  {new Date(r.created_at).toLocaleDateString("en-GB")}
                </span>
                <span className="tag">{r.status}</span>
              </div>
              <p className="description">{r.body}</p>
              <p className="fine-print">
                Usefulness: {r.usefulness || "Not rated"} · Contact permission:{" "}
                {r.allow_contact ? "Yes" : "No"} · Page: {r.page_path}
              </p>
              <p className="fine-print">Clarity before/now: {r.clarity_before ?? "—"} / {r.clarity_after ?? "—"} · Recommend: {r.recommend_score ?? "—"} / 10</p>
              <p className="fine-print">
                {r.allow_contact && r.contact_email
                  ? "Contact: " + r.contact_email
                  : "Do not contact: permission not given."}
              </p>
              <ActionForm action={reviewFeedback} label="Save review">
                <input type="hidden" name="id" value={r.id} />
                <label>
                  Status
                  <select name="status" defaultValue={r.status}>
                    <option>new</option>
                    <option>reviewing</option>
                    <option>resolved</option>
                  </select>
                </label>
                <label>
                  Internal note
                  <textarea name="note" maxLength={4000} rows={2} />
                </label>
              </ActionForm>
              {notes
                ?.filter((n) => n.feedback_id === r.id)
                .map((n) => (
                  <p key={n.id} className="internal-note">
                    <b>Internal note:</b> {n.body}
                  </p>
                ))}
            </section>
          ))
        : !error && (
            <div className="empty">
              <h2>No feedback in this view.</h2>
              <p>New reports will appear here as students submit them.</p>
            </div>
          )}
    </>
  );
}
