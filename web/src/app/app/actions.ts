"use server";
import { session } from "@/lib/data";
import { logEvent } from "@/lib/events";
import type { FormState } from "@/lib/types";
import { revalidatePath } from "next/cache";
import { z } from "zod";
function text(f: FormData, key: string) {
  return String(f.get(key) || "").trim();
}
function number(f: FormData, key: string) {
  const value = text(f, key);
  return value === "" ? null : Number(value);
}
export async function saveAcademic(
  _: FormState,
  f: FormData,
): Promise<FormState> {
  const { db, user } = await session();
  const input = z
    .object({
      full_name: z.string().min(1).max(100),
      department_id: z.number().int().positive().nullable(),
      target_career_id: z.number().int().positive().nullable(),
      level: z
        .union([
          z.literal(100),
          z.literal(200),
          z.literal(300),
          z.literal(400),
          z.literal(500),
          z.literal(600),
          z.literal(700),
        ])
        .nullable(),
      cgpa: z.number().min(0).max(5).nullable(),
      data_consent: z.boolean(),
    })
    .safeParse({
      full_name: text(f, "full_name"),
      department_id: number(f, "department_id"),
      target_career_id: number(f, "target_career_id"),
      level: number(f, "level"),
      cgpa: number(f, "cgpa"),
      data_consent: f.get("consent") === "on",
    });
  if (!input.success)
    return {
      error: "Check your name, department, career, level, and CGPA (0–5).",
    };

  const customDept = text(f, "custom_department");
  const formattedCustomDept = customDept
    ? customDept
        .split(" ")
        .map((w) => w.charAt(0).toUpperCase() + w.slice(1).toLowerCase())
        .join(" ")
    : null;

  try {
    const updateData: Record<string, unknown> = {
      ...input.data,
      consent_at: input.data.data_consent ? new Date().toISOString() : null,
      consent_version: "web-1",
    };
    updateData.custom_department = formattedCustomDept;
    const { error } = await db
      .from("profiles")
      .update(updateData)
      .eq("id", user.id);
    if (error)
      return { error: "Your profile could not be saved. Please try again." };
    revalidatePath("/app", "layout");
    revalidatePath("/onboarding");
    await logEvent("profile_academic_saved");
    return {
      success:
        "Profile saved. " +
        (input.data.data_consent
          ? "Personalized recommendations are enabled."
          : "Personalization and usage analytics are paused."),
    };
  } catch {
    return {
      error:
        "Connection interrupted. Your changes were not confirmed; please retry.",
    };
  }
}
export async function saveSkills(
  _: FormState,
  f: FormData,
): Promise<FormState> {
  const { db } = await session();
  const ratings = Array.from(f.entries())
    .filter(([k]) => /^skill_\d+$/.test(k))
    .map(([k, v]) => ({ skill_id: Number(k.slice(6)), rank: Number(v) }));
  if (
    !ratings.length ||
    ratings.some((r) => !Number.isInteger(r.rank) || r.rank < 0 || r.rank > 4)
  )
    return { error: "Choose a skill level from 0 to 4." };
  try {
    const { error } = await db.rpc("save_my_skills", { ratings });
    if (error) return { error: "Skills could not be saved. Please try again." };
    revalidatePath("/app", "layout");
    revalidatePath("/onboarding");
    await logEvent("skills_saved");
    return { success: "Your skill ratings are saved." };
  } catch {
    return { error: "Could not connect. Please retry saving your ratings." };
  }
}
export async function saveInterests(
  _: FormState,
  f: FormData,
): Promise<FormState> {
  const { db } = await session();
  const ids = f.getAll("industry").map(Number);
  if (ids.some((n) => !Number.isInteger(n) || n < 1))
    return { error: "Choose valid interests." };
  const { error } = await db.rpc("save_my_interests", { industry_ids: ids });
  if (error)
    return { error: "Interests could not be saved. Please try again." };
  revalidatePath("/app", "layout");
  revalidatePath("/onboarding");
  await logEvent("interests_saved");
  return { success: "Interests saved." };
}
export async function toggleSaved(
  _: FormState,
  f: FormData,
): Promise<FormState> {
  const { db, user } = await session();
  const id = text(f, "id");
  if (!z.uuid().safeParse(id).success) return { error: "Invalid opportunity." };
  const remove = f.get("remove") === "true";
  try {
    const result = remove
      ? await db
          .from("saved_opportunities")
          .delete()
          .eq("student_id", user.id)
          .eq("opportunity_id", id)
      : await db
          .from("saved_opportunities")
          .upsert(
            { student_id: user.id, opportunity_id: id },
            { onConflict: "student_id,opportunity_id" },
          );
    if (result.error) return { error: "Could not update saved opportunities." };
    revalidatePath("/app", "layout");
    if (!remove)
      await logEvent("opportunity_saved", { type: "opportunity", id });
    return { success: remove ? "Removed from saved." : "Opportunity saved." };
  } catch {
    return { error: "Connection interrupted. Please retry." };
  }
}
export async function sendFeedback(
  _: FormState,
  f: FormData,
): Promise<FormState> {
  const { db, user } = await session();
  const category = text(f, "category"),
    body = text(f, "body"),
    rating = number(f, "rating"),
    clarityBefore = number(f, "clarity_before"),
    clarityAfter = number(f, "clarity_after"),
    recommendScore = number(f, "recommend_score");
  if (
    !["problem", "idea", "experience", "account"].includes(category) ||
    body.length < 10 ||
    body.length > 4000 ||
    [rating, clarityBefore, clarityAfter].some((value) => value !== null && (!Number.isInteger(value) || value < 1 || value > 5)) ||
    (recommendScore !== null && (!Number.isInteger(recommendScore) || recommendScore < 0 || recommendScore > 10))
  )
    return {
      error:
        "Choose a category and write 10–4,000 characters. A rating is optional.",
    };
  const requestId = text(f, "request_id");
  if (!z.uuid().safeParse(requestId).success)
    return { error: "Please refresh this form and try again." };
  try {
    const { error } = await db
      .from("feedback_requests")
      .insert({
        id: requestId,
        student_id: user.id,
        category,
        body,
        usefulness: rating,
        clarity_before: clarityBefore,
        clarity_after: clarityAfter,
        recommend_score: recommendScore,
        allow_contact: f.get("contact") === "on",
        contact_email: f.get("contact") === "on" ? user.email : null,
        page_path: text(f, "page").slice(0, 150),
        app_version: "web-0.1",
      });
    if (error && error.code !== "23505")
      return {
        error:
          "Feedback could not be sent. Please retry; your text is still here.",
      };
    revalidatePath("/app/feedback");
    return {
      success:
        "Thank you. Your feedback is recorded. You can track its status below.",
    };
  } catch {
    return { error: "Could not send feedback. Please try again." };
  }
}
export async function reviewFeedback(
  _: FormState,
  f: FormData,
): Promise<FormState> {
  const { db, profile } = await session();
  if (profile.role !== "admin") return { error: "Access denied." };
  const status = text(f, "status");
  if (!["new", "reviewing", "resolved"].includes(status))
    return { error: "Choose a valid status." };
  const id = text(f, "id");
  if (!z.uuid().safeParse(id).success) return { error: "Invalid report." };
  const { error } = await db
    .from("feedback_requests")
    .update({ status })
    .eq("id", id);
  if (error) return { error: "Could not update this report." };
  const note = text(f, "note");
  if (note) {
    if (note.length > 4000)
      return {
        error: "Status saved, but the note must be under 4,000 characters.",
      };
    const { error: n } = await db
      .from("feedback_notes")
      .insert({ feedback_id: id, author_id: profile.id, body: note });
    if (n) return { error: "Status saved, but the note could not be saved." };
  }
  revalidatePath("/app/admin");
  return { success: "Review saved." };
}

export async function completeSkillLearning(
  _: FormState,
  f: FormData,
): Promise<FormState> {
  const { db } = await session();
  const skillId = number(f, "skill_id");
  const resourceId = number(f, "resource_id");
  const proofUrl = text(f, "proof_url");
  const reflection = text(f, "reflection");

  if (!skillId || !Number.isInteger(skillId) || skillId < 1) {
    return { error: "Invalid skill selected." };
  }
  if (proofUrl) {
    try {
      const u = new URL(proofUrl);
      if (!["http:", "https:"].includes(u.protocol)) {
        return { error: "Proof link must start with https:// or http://." };
      }
    } catch {
      return { error: "Enter a valid URL for your proof of work." };
    }
  }
  if (reflection.length > 1000) {
    return { error: "Reflection must be under 1,000 characters." };
  }

  try {
    const { data, error } = await db.rpc("complete_skill_learning", {
      p_skill_id: skillId,
      p_resource_id: resourceId,
      p_proof_url: proofUrl || null,
      p_reflection: reflection || null,
    });
    if (error) {
      return { error: "Could not record completion. Please try again." };
    }
    revalidatePath("/app", "layout");
    revalidatePath("/app/roadmap");
    revalidatePath("/app/opportunities");
    await logEvent("skill_learning_completed", {
      type: "skill",
      id: String(skillId),
      metadata: { achieved_rank: data, has_proof: Boolean(proofUrl) },
    });
    const labels = ["Not yet", "Beginner", "Intermediate", "Advanced", "Expert"];
    const rankLabel = labels[Number(data)] || "Intermediate";
    return {
      success: `Module completed! Your verified skill level is now ${rankLabel}.`,
    };
  } catch {
    return { error: "Connection interrupted. Please retry." };
  }
}

export async function publishOpportunity(
  _: FormState,
  f: FormData,
): Promise<FormState> {
  const { db, profile } = await session();
  if (profile.role !== "admin") return { error: "Access denied." };

  const rawText = text(f, "raw_text");
  const url = text(f, "url");
  const manualTitle = text(f, "title");
  const manualOrg = text(f, "organization");
  const manualCategory = text(f, "category");
  const manualLocation = text(f, "location");
  const deadline = text(f, "deadline");

  try {
    const parsedUrl = new URL(url);
    if (!["http:", "https:"].includes(parsedUrl.protocol)) {
      return { error: "Opportunity URL must start with https:// or http://." };
    }
  } catch {
    return { error: "Enter a valid opportunity URL." };
  }

  if (!rawText && !manualTitle) {
    return { error: "Paste an opportunity description or enter a title." };
  }

  const [{ data: allSkills }, { data: allCareers }] = await Promise.all([
    db.from("skills").select("slug, name"),
    db.from("careers").select("slug, name"),
  ]);

  const validSkills = new Set((allSkills || []).map((s: { slug: string }) => s.slug));
  const validCareers = new Set((allCareers || []).map((c: { slug: string }) => c.slug));

  let title = manualTitle || rawText.split("\n")[0].slice(0, 120);
  let organization = manualOrg || "Partner Organization";
  let category = manualCategory || "internship";
  let location = manualLocation || "Nigeria / Remote";
  let isRemote = /remote|online|anywhere/i.test(`${rawText} ${location}`);
  let skillSlugs: string[] = [];
  let careerSlugs: string[] = [];

  const geminiKey = process.env.GEMINI_API_KEY;
  if (geminiKey && rawText) {
    try {
      const prompt = `Extract structured opportunity metadata from the text below.
Return ONLY valid JSON with keys:
"title" (string), "organization" (string), "category" (one of: internship, job, fellowship, scholarship, hackathon, training),
"location" (string), "is_remote" (boolean),
"skill_slugs" (array of 1-6 slugs from: ${Array.from(validSkills).join(", ")}),
"career_slugs" (array of 1-3 slugs from: ${Array.from(validCareers).join(", ")}).

Text:
${rawText.slice(0, 2500)}`;
      const res = await fetch(
        `https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent?key=${geminiKey}`,
        {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify({
            contents: [{ parts: [{ text: prompt }] }],
            generationConfig: { responseMimeType: "application/json", temperature: 0.1 },
          }),
        },
      );
      if (res.ok) {
        const payload = await res.json();
        const extracted = JSON.parse(
          payload?.candidates?.[0]?.content?.parts?.[0]?.text || "{}",
        );
        if (!manualTitle && extracted.title) title = String(extracted.title);
        if (!manualOrg && extracted.organization) organization = String(extracted.organization);
        if (!manualCategory && extracted.category) category = String(extracted.category);
        if (!manualLocation && extracted.location) location = String(extracted.location);
        if (typeof extracted.is_remote === "boolean") isRemote = extracted.is_remote;
        skillSlugs = (extracted.skill_slugs || []).filter((s: string) => validSkills.has(s));
        careerSlugs = (extracted.career_slugs || []).filter((c: string) => validCareers.has(c));
      }
    } catch {
      /* fall back to deterministic matching */
    }
  }

  if (!skillSlugs.length) {
    const hay = `${title} ${rawText}`.toLowerCase();
    skillSlugs = (allSkills || [])
      .filter((s: { slug: string; name: string }) =>
        hay.includes(s.slug.replace(/-/g, " ")) || hay.includes(s.name.toLowerCase()),
      )
      .map((s: { slug: string }) => s.slug)
      .slice(0, 6);
  }

  try {
    const { error } = await db.rpc("admin_publish_opportunity", {
      p_title: title,
      p_organization: organization,
      p_category: category,
      p_url: url,
      p_description: rawText || title,
      p_location: location,
      p_is_remote: isRemote,
      p_deadline: deadline || null,
      p_skill_slugs: skillSlugs,
      p_career_slugs: careerSlugs,
    });
    if (error) return { error: "Could not publish opportunity: " + error.message };
    revalidatePath("/app", "layout");
    revalidatePath("/app/opportunities");
    revalidatePath("/app/admin");
    return {
      success: `Published "${title}" (${skillSlugs.length} skills auto-tagged).`,
    };
  } catch {
    return { error: "Connection interrupted while publishing." };
  }
}

export async function suggestLearningResource(
  _: FormState,
  f: FormData,
): Promise<FormState> {
  const { db } = await session();
  const skillId = number(f, "skill_id");
  const resourceType = text(f, "resource_type");
  const title = text(f, "title");
  const url = text(f, "url");
  const provider = text(f, "provider") || "Community";
  const difficulty = text(f, "difficulty") || "beginner";

  if (!skillId || skillId < 1) return { error: "Invalid skill." };
  if (!["video", "guide"].includes(resourceType)) {
    return { error: "Choose video or guide." };
  }
  if (title.length < 3) return { error: "Enter a descriptive title." };
  try {
    const u = new URL(url);
    if (!["http:", "https:"].includes(u.protocol)) {
      return { error: "URL must start with https:// or http://." };
    }
  } catch {
    return { error: "Enter a valid URL." };
  }

  const { error } = await db.rpc("suggest_learning_resource", {
    p_skill_id: skillId,
    p_resource_type: resourceType,
    p_title: title,
    p_url: url,
    p_provider: provider,
    p_difficulty: difficulty,
  });
  if (error) return { error: "Could not submit suggestion. Please try again." };
  revalidatePath("/app/roadmap");
  revalidatePath("/app/admin");
  return { success: "Resource suggested! It is queued for admin approval." };
}

export async function reviewLearningResource(
  _: FormState,
  f: FormData,
): Promise<FormState> {
  const { db, profile } = await session();
  if (profile.role !== "admin") return { error: "Access denied." };
  const id = number(f, "resource_id");
  const approve = f.get("approve") === "true";
  if (!id || id < 1) return { error: "Invalid resource." };
  const { error } = await db.rpc("review_learning_resource", {
    p_resource_id: id,
    p_approve: approve,
  });
  if (error) return { error: "Could not review resource." };
  revalidatePath("/app/admin");
  revalidatePath("/app/roadmap");
  return { success: approve ? "Resource approved and live." : "Suggestion removed." };
}
