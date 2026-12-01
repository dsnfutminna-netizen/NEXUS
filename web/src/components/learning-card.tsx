"use client";
import { useState } from "react";
import { BookOpen, PlayCircle, CheckCircle2, ExternalLink } from "lucide-react";
import type { LearningResource, SkillCompletion } from "@/lib/types";
import { ActionForm } from "./form";
import { completeSkillLearning } from "@/app/app/actions";
import { levels, safeUrl } from "@/lib/intelligence";

function youtubeEmbedUrl(rawUrl: string): string | null {
  try {
    const u = new URL(rawUrl);
    if (u.hostname.includes("youtube.com")) {
      const v = u.searchParams.get("v");
      return v ? `https://www.youtube-nocookie.com/embed/${v}` : null;
    }
    if (u.hostname === "youtu.be") {
      const id = u.pathname.replace("/", "");
      return id ? `https://www.youtube-nocookie.com/embed/${id}` : null;
    }
    return null;
  } catch {
    return null;
  }
}

export function LearningCard({
  skillId,
  skillName,
  resources,
  completion,
  defaultOpen = false,
}: {
  skillId: number;
  skillName: string;
  resources: LearningResource[];
  completion?: SkillCompletion;
  defaultOpen?: boolean;
}) {
  const videos = resources.filter((r) => r.resource_type === "video");
  const guides = resources.filter((r) => r.resource_type === "guide");
  const [tab, setTab] = useState<"video" | "guide">(
    videos.length > 0 ? "video" : "guide",
  );
  const [showProofForm, setShowProofForm] = useState(defaultOpen);

  if (!resources.length) return null;

  const activeList = tab === "video" && videos.length ? videos : guides;
  const activeResource = activeList[0] || resources[0];
  const embedSrc =
    activeResource?.resource_type === "video"
      ? youtubeEmbedUrl(activeResource.url)
      : null;
  const safeHref = safeUrl(activeResource?.url || "");

  return (
    <div
      className="card"
      style={{
        marginTop: "1rem",
        padding: "1.25rem",
        border: "1px solid var(--line)",
        borderRadius: "12px",
        background: "var(--surface, #fff)",
      }}
    >
      <div
        style={{
          display: "flex",
          flexWrap: "wrap",
          justifyContent: "space-between",
          alignItems: "center",
          gap: "0.75rem",
          marginBottom: "1rem",
        }}
      >
        <div>
          <span className="eyebrow">CURATED LEARNING PATHWAY</span>
          <h3 style={{ margin: "0.25rem 0 0" }}>Master {skillName}</h3>
        </div>
        <div style={{ display: "flex", gap: "0.5rem", flexWrap: "wrap" }}>
          {videos.length > 0 && (
            <button
              type="button"
              className={
                "button " + (tab === "video" ? "" : "secondary")
              }
              onClick={() => setTab("video")}
              style={{ display: "inline-flex", alignItems: "center", gap: 6 }}
            >
              <PlayCircle size={16} />
              Watch (Video)
            </button>
          )}
          {guides.length > 0 && (
            <button
              type="button"
              className={
                "button " + (tab === "guide" ? "" : "secondary")
              }
              onClick={() => setTab("guide")}
              style={{ display: "inline-flex", alignItems: "center", gap: 6 }}
            >
              <BookOpen size={16} />
              Read (Guide)
            </button>
          )}
        </div>
      </div>

      {activeResource && (
        <div>
          <p style={{ margin: "0 0 0.5rem", fontWeight: 600 }}>
            {activeResource.title}
          </p>
          <p className="fine-print" style={{ margin: "0 0 0.75rem" }}>
            Provider: <b>{activeResource.provider}</b> · Est.{" "}
            {activeResource.estimated_hours} hrs
          </p>

          {embedSrc && (
            <div
              style={{
                position: "relative",
                paddingBottom: "56.25%",
                height: 0,
                overflow: "hidden",
                borderRadius: "10px",
                marginBottom: "0.75rem",
                background: "#0f172a",
              }}
            >
              <iframe
                src={embedSrc}
                title={activeResource.title}
                allow="accelerometer; autoplay; clipboard-write; encrypted-media; gyroscope; picture-in-picture"
                allowFullScreen
                style={{
                  position: "absolute",
                  top: 0,
                  left: 0,
                  width: "100%",
                  height: "100%",
                  border: 0,
                }}
              />
            </div>
          )}

          {safeHref && (
            <a
              href={safeHref}
              target="_blank"
              rel="noopener noreferrer"
              className="text-link"
              style={{ display: "inline-flex", alignItems: "center", gap: 5 }}
            >
              Open {activeResource.resource_type === "video" ? "on YouTube" : "reading guide"}
              <ExternalLink size={14} />
            </a>
          )}
        </div>
      )}

      <div
        style={{
          marginTop: "1rem",
          paddingTop: "1rem",
          borderTop: "1px solid var(--line)",
        }}
      >
        {completion ? (
          <div
            style={{
              display: "flex",
              flexWrap: "wrap",
              alignItems: "center",
              justifyContent: "space-between",
              gap: "0.5rem",
            }}
          >
            <span
              className="tag positive"
              style={{ display: "inline-flex", alignItems: "center", gap: 6 }}
            >
              <CheckCircle2 size={14} />
              Completed · Verified {levels[completion.achieved_rank] || "Intermediate"}
            </span>
            {completion.proof_url && safeUrl(completion.proof_url) && (
              <a
                href={safeUrl(completion.proof_url)!}
                target="_blank"
                rel="noopener noreferrer"
                className="fine-print"
              >
                View submitted proof ↗
              </a>
            )}
          </div>
        ) : (
          <>
            <button
              type="button"
              className="button secondary"
              onClick={() => setShowProofForm((v) => !v)}
            >
              {showProofForm
                ? "Hide completion form"
                : "I completed this module — submit proof ✓"}
            </button>
            {showProofForm && (
              <div style={{ marginTop: "0.75rem" }}>
                <ActionForm
                  action={completeSkillLearning}
                  label="Verify & upgrade my skill level →"
                >
                  <input type="hidden" name="skill_id" value={skillId} />
                  {activeResource && (
                    <input
                      type="hidden"
                      name="resource_id"
                      value={activeResource.id}
                    />
                  )}
                  <label>
                    Proof of work link (optional — GitHub, Figma, Colab, or project URL)
                    <input
                      name="proof_url"
                      type="url"
                      placeholder="https://github.com/..."
                    />
                  </label>
                  <label>
                    Quick reflection (optional — what did you build or learn?)
                    <textarea
                      name="reflection"
                      rows={2}
                      maxLength={1000}
                      placeholder="Built a query script / completed the 3D bracket model..."
                    />
                  </label>
                </ActionForm>
              </div>
            )}
          </>
        )}
      </div>
    </div>
  );
}
