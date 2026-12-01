-- Sprint 3 Migration: Curated Skill Learning Cards, Proof-of-Completion & Real-Time Admin Telemetry

-- 1. CURATED LEARNING RESOURCES (Video + Text/Guide per skill)
create table if not exists public.skill_learning_resources (
  id              bigint generated always as identity primary key,
  skill_id        bigint not null references public.skills(id) on delete cascade,
  resource_type   text not null check (resource_type in ('video', 'guide')),
  title           text not null,
  url             text not null,
  provider        text not null,
  estimated_hours numeric(4,1) not null default 2.0,
  created_at      timestamptz not null default now(),
  unique (skill_id, url)
);

create index if not exists idx_learning_resources_skill on public.skill_learning_resources(skill_id);

alter table public.skill_learning_resources enable row level security;

drop policy if exists "learning_resources_readable"
  on public.skill_learning_resources;

create policy "learning_resources_readable"
  on public.skill_learning_resources
  for select
  to authenticated, anon
  using (true);

-- 2. SKILL COMPLETIONS (Proof-of-Work & Verified Skill Progression)
create table if not exists public.skill_completions (
  id            uuid primary key default gen_random_uuid(),
  student_id    uuid not null references public.profiles(id) on delete cascade,
  skill_id      bigint not null references public.skills(id) on delete cascade,
  resource_id   bigint references public.skill_learning_resources(id) on delete set null,
  proof_url     text,
  reflection    text,
  achieved_rank smallint not null default 2 check (achieved_rank between 1 and 4),
  created_at    timestamptz not null default now(),
  unique (student_id, skill_id)
);

create index if not exists idx_skill_completions_student on public.skill_completions(student_id);
create index if not exists idx_skill_completions_skill on public.skill_completions(skill_id);

alter table public.skill_completions enable row level security;

drop policy if exists "skill_completions_own_select"
  on public.skill_completions;

create policy "skill_completions_own_select"
  on public.skill_completions
  for select
  to authenticated
  using (auth.uid() = student_id or public.is_pilot_admin());

drop policy if exists "skill_completions_own_insert"
  on public.skill_completions;

create policy "skill_completions_own_insert"
  on public.skill_completions
  for insert
  to authenticated
  with check (auth.uid() = student_id);

drop policy if exists "skill_completions_own_update"
  on public.skill_completions;

create policy "skill_completions_own_update"
  on public.skill_completions
  for update
  to authenticated
  using (auth.uid() = student_id)
  with check (auth.uid() = student_id);

-- 3. RPC: COMPLETE SKILL LEARNING & ADVANCE VERIFIED RANK
create or replace function public.complete_skill_learning(
  p_skill_id bigint,
  p_resource_id bigint default null,
  p_proof_url text default null,
  p_reflection text default null
) returns smallint
language plpgsql
security invoker
set search_path = public
as $$
declare
  caller uuid := auth.uid();
  current_rank smallint := 0;
  new_rank smallint := 2;
  clean_url text := nullif(trim(coalesce(p_proof_url, '')), '');
  clean_reflection text := nullif(trim(coalesce(p_reflection, '')), '');
begin
  if caller is null then
    raise exception 'Authentication required';
  end if;

  if clean_url is not null and clean_url !~ '^https?://[^/]+' then
    raise exception 'Proof URL must start with http:// or https://';
  end if;

  select coalesce(proficiency_rank, 0) into current_rank
  from public.student_skills
  where student_id = caller and skill_id = p_skill_id;

  -- Completing a curated module + proof moves student at least to Intermediate (2),
  -- or advances +1 up to Expert (4).
  new_rank := least(4, greatest(coalesce(current_rank, 0) + 1, 2));

  insert into public.skill_completions (student_id, skill_id, resource_id, proof_url, reflection, achieved_rank)
  values (caller, p_skill_id, p_resource_id, clean_url, clean_reflection, new_rank)
  on conflict (student_id, skill_id) do update
    set resource_id = coalesce(excluded.resource_id, skill_completions.resource_id),
        proof_url = coalesce(excluded.proof_url, skill_completions.proof_url),
        reflection = coalesce(excluded.reflection, skill_completions.reflection),
        achieved_rank = greatest(skill_completions.achieved_rank, excluded.achieved_rank),
        created_at = now();

  insert into public.student_skills (student_id, skill_id, proficiency_rank, self_assessed, updated_at)
  values (caller, p_skill_id, new_rank, false, now())
  on conflict (student_id, skill_id) do update
    set proficiency_rank = greatest(student_skills.proficiency_rank, excluded.proficiency_rank),
        self_assessed = false,
        updated_at = now();

  return new_rank;
end $$;

revoke all on function public.complete_skill_learning(bigint, bigint, text, text) from public, anon;
grant execute on function public.complete_skill_learning(bigint, bigint, text, text) to authenticated;

-- 4. SEED CURATED LEARNING RESOURCES FOR TOP 20 BOTTLENECK SKILLS
insert into public.skill_learning_resources (skill_id, resource_type, title, url, provider, estimated_hours)
select s.id, v.resource_type, v.title, v.url, v.provider, v.estimated_hours
from (values
  -- Python
  ('python', 'video', 'Python for Everybody — Full University Course', 'https://www.youtube.com/watch?v=8DvywoWv6fI', 'YouTube (freeCodeCamp)', 4.0),
  ('python', 'guide', 'Official Python Tutorial & Data Structures Guide', 'https://docs.python.org/3/tutorial/', 'Python Docs', 3.0),
  -- SQL
  ('sql', 'video', 'SQL Tutorial for Beginners — Full Database Course', 'https://www.youtube.com/watch?v=HXV3zeQKqGY', 'YouTube (freeCodeCamp)', 4.0),
  ('sql', 'guide', 'SQLBolt Interactive Lessons & Queries', 'https://sqlbolt.com/', 'SQLBolt', 2.5),
  -- Data Analysis
  ('data-analysis', 'video', 'Data Analysis with Python & Pandas Full Course', 'https://www.youtube.com/watch?v=r-uOLxNrNk8', 'YouTube (freeCodeCamp)', 4.5),
  ('data-analysis', 'guide', 'Kaggle Pandas & Data Cleaning Micro-Course', 'https://www.kaggle.com/learn/pandas', 'Kaggle Learn', 3.0),
  -- Machine Learning
  ('machine-learning', 'video', 'Machine Learning for Everybody (Scikit-Learn)', 'https://www.youtube.com/watch?v=i_LwzRVP7bg', 'YouTube (freeCodeCamp)', 3.5),
  ('machine-learning', 'guide', 'Kaggle Intro to Machine Learning', 'https://www.kaggle.com/learn/intro-to-machine-learning', 'Kaggle Learn', 3.0),
  -- Statistics
  ('statistics', 'video', 'Statistics Fundamentals — StatQuest Crash Course', 'https://www.youtube.com/watch?v=qBigTkBLU6g', 'YouTube (StatQuest)', 2.5),
  ('statistics', 'guide', 'Seeing Theory: Visual Intro to Probability & Stats', 'https://seeing-theory.brown.edu/', 'Brown University', 2.0),
  -- Git
  ('git', 'video', 'Git and GitHub for Beginners — Crash Course', 'https://www.youtube.com/watch?v=RGOj5yH7evk', 'YouTube (freeCodeCamp)', 1.5),
  ('git', 'guide', 'Pro Git Book — Getting Started & Branching', 'https://git-scm.com/book/en/v2', 'Git Official Docs', 2.0),
  -- JavaScript
  ('javascript', 'video', 'JavaScript Programming — Full Course', 'https://www.youtube.com/watch?v=jS4aFq5-91M', 'YouTube (freeCodeCamp)', 5.0),
  ('javascript', 'guide', 'MDN JavaScript Guide & Reference', 'https://developer.mozilla.org/en-US/docs/Web/JavaScript/Guide', 'MDN Web Docs', 3.5),
  -- React
  ('react', 'video', 'React Course for Beginners — Components & Hooks', 'https://www.youtube.com/watch?v=bMknfKXIFA8', 'YouTube (freeCodeCamp)', 4.0),
  ('react', 'guide', 'React Official Learn Guide (Thinking in React)', 'https://react.dev/learn', 'React Docs', 3.0),
  -- Docker
  ('docker', 'video', 'Docker Tutorial for Beginners — Containers & Images', 'https://www.youtube.com/watch?v=fqMOX6JJhGo', 'YouTube (freeCodeCamp)', 2.0),
  ('docker', 'guide', 'Docker Official Get Started Workshop', 'https://docs.docker.com/get-started/', 'Docker Docs', 2.0),
  -- Cloud Platforms
  ('cloud-platforms', 'video', 'AWS Cloud Practitioner Essentials Full Course', 'https://www.youtube.com/watch?v=SOTamWNgDKc', 'YouTube (freeCodeCamp)', 4.0),
  ('cloud-platforms', 'guide', 'AWS Skill Builder Cloud Essentials', 'https://explore.skillbuilder.aws/learn', 'AWS Skill Builder', 3.0),
  -- Linux CLI
  ('linux-cli', 'video', 'Linux Command Line Full Course for Beginners', 'https://www.youtube.com/watch?v=ZtqBQ68cfJc', 'YouTube (freeCodeCamp)', 3.0),
  ('linux-cli', 'guide', 'The Linux Command Line — Shell Basics', 'https://ubuntu.com/tutorials/command-line-for-beginners', 'Ubuntu Tutorials', 1.5),
  -- Figma
  ('figma', 'video', 'Figma UI Design Tutorial — Wireframes to Prototype', 'https://www.youtube.com/watch?v=FTFaQWZBqQ8', 'YouTube (AJ&Smart)', 2.0),
  ('figma', 'guide', 'Figma Learn Design — Fundamentals', 'https://help.figma.com/hc/en-us/sections/4405269443607', 'Figma Help Center', 2.0),
  -- UX Research
  ('ux-research', 'video', 'UX Research Methods & User Interviews', 'https://www.youtube.com/watch?v=WpzmOH0hrEM', 'YouTube (NNgroup)', 1.5),
  ('ux-research', 'guide', 'Nielsen Norman Group UX Research Cheat Sheet', 'https://www.nngroup.com/articles/ux-research-cheat-sheet/', 'NN/g', 1.5),
  -- SolidWorks & 3D CAD
  ('cad-solidworks', 'video', 'SolidWorks Complete Beginner Tutorial — 3D Modeling', 'https://www.youtube.com/watch?v=qtgmGkcxGwE', 'YouTube (CAD CAM Tutorial)', 3.0),
  ('cad-solidworks', 'guide', 'Onshape / CAD Fundamentals Learning Center', 'https://learn.onshape.com/', 'Onshape Learning', 3.0),
  -- Embedded C
  ('embedded-c', 'video', 'Embedded Systems & C Programming Course', 'https://www.youtube.com/watch?v=3V9eqvkMzHA', 'YouTube (freeCodeCamp)', 4.0),
  ('embedded-c', 'guide', 'Arduino & Embedded C Reference Guide', 'https://docs.arduino.cc/learn/', 'Arduino Docs', 2.5),
  -- IoT & Sensors
  ('iot-sensors', 'video', 'IoT Full Course — ESP32, Sensors & MQTT', 'https://www.youtube.com/watch?v=h0gWfVCSGQQ', 'YouTube (Simplilearn)', 3.0),
  ('iot-sensors', 'guide', 'ESP32 & Sensor Integration Getting Started', 'https://randomnerdtutorials.com/getting-started-with-esp32/', 'Random Nerd Tutorials', 2.5),
  -- PLC & Industrial Automation
  ('plc-automation', 'video', 'PLC Programming & Ladder Logic Basics', 'https://www.youtube.com/watch?v=PLYos70w68c', 'YouTube (RealPars)', 2.0),
  ('plc-automation', 'guide', 'PLC Academy — Ladder Logic & Industrial Control', 'https://www.plcacademy.com/ladder-logic-tutorial/', 'PLC Academy', 2.0),
  -- Health Informatics
  ('health-informatics', 'video', 'Introduction to Health Informatics & EHR Systems', 'https://www.youtube.com/watch?v=4p1T2h0j9wQ', 'YouTube (HealthIT)', 1.5),
  ('health-informatics', 'guide', 'WHO Digital Health & Informatics Foundations', 'https://www.who.int/health-topics/digital-health', 'WHO Digital Health', 2.0),
  -- Technical Writing
  ('technical-writing', 'video', 'Technical Writing & API Documentation Crash Course', 'https://www.youtube.com/watch?v=8Y6aJ2v9vQ8', 'YouTube (freeCodeCamp)', 2.0),
  ('technical-writing', 'guide', 'Google Technical Writing Courses (One & Two)', 'https://developers.google.com/tech-writing', 'Google Developers', 3.0),
  -- Workflow Automation
  ('no-code-automation', 'video', 'Workflow Automation with n8n & Make — Full Guide', 'https://www.youtube.com/watch?v=1MwSoB0gnM4', 'YouTube (Automation)', 2.0),
  ('no-code-automation', 'guide', 'n8n & Webhook Automation Documentation', 'https://docs.n8n.io/courses/', 'n8n Docs', 2.0)
) as v(skill_slug, resource_type, title, url, provider, estimated_hours)
join public.skills s on s.slug = v.skill_slug
on conflict (skill_id, url) do nothing;

-- 5. REAL-TIME ADMIN TELEMETRY RPC
create or replace function public.admin_telemetry() returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  result jsonb;
begin
  if not public.is_pilot_admin() then
    return '{}'::jsonb;
  end if;

  select jsonb_build_object(
    'departments', coalesce((
      select jsonb_agg(row_to_json(d)) from (
        select
          coalesce(nullif(trim(p.custom_department), ''), dep.name, 'Unassigned') as name,
          count(*)::int as students
        from public.profiles p
        left join public.departments dep on dep.id = p.department_id
        where p.role = 'student'
        group by 1
        order by students desc, name asc
        limit 10
      ) d
    ), '[]'::jsonb),

    'careers', coalesce((
      select jsonb_agg(row_to_json(c)) from (
        select
          coalesce(car.name, 'Undecided') as name,
          count(*)::int as students
        from public.profiles p
        left join public.careers car on car.id = p.target_career_id
        where p.role = 'student'
        group by 1
        order by students desc, name asc
        limit 10
      ) c
    ), '[]'::jsonb),

    'skill_deficits', coalesce((
      select jsonb_agg(row_to_json(sd)) from (
        select
          s.name as skill,
          s.slug as slug,
          count(*)::int as students_with_gap
        from public.profiles p
        join public.career_required_skills crs on crs.career_id = p.target_career_id
        join public.skills s on s.id = crs.skill_id
        left join public.student_skills ss on ss.student_id = p.id and ss.skill_id = crs.skill_id
        where p.role = 'student'
          and p.target_career_id is not null
          and coalesce(ss.proficiency_rank, 0) < crs.target_rank
        group by s.id, s.name, s.slug
        order by students_with_gap desc, s.name asc
        limit 10
      ) sd
    ), '[]'::jsonb),

    'completions_total', (select count(*)::int from public.skill_completions),

    'recent_completions', coalesce((
      select jsonb_agg(row_to_json(rc)) from (
        select
          p.full_name as student_name,
          s.name as skill_name,
          sc.achieved_rank,
          sc.proof_url,
          sc.created_at
        from public.skill_completions sc
        join public.profiles p on p.id = sc.student_id
        join public.skills s on s.id = sc.skill_id
        order by sc.created_at desc
        limit 10
      ) rc
    ), '[]'::jsonb),

    'digest_sent_count', (
      select count(*)::int from public.events where event_type = 'digest_email_sent'
    ),

    'recent_events', coalesce((
      select jsonb_agg(row_to_json(re)) from (
        select
          coalesce(p.full_name, 'System / Anonymous') as student_name,
          e.event_type,
          e.created_at
        from public.events e
        left join public.profiles p on p.id = e.student_id
        order by e.created_at desc
        limit 15
      ) re
    ), '[]'::jsonb)
  ) into result;

  return result;
end $$;

revoke all on function public.admin_telemetry() from public, anon;
grant execute on function public.admin_telemetry() to authenticated;
