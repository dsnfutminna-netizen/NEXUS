-- Sprint 1 Migration: Comprehensive FUTMinna Departments, Custom Department Field, Diverse Careers & Baseline Skills

-- 1. EXPAND FUTMINNA DEPARTMENTS (All Faculties)
insert into public.departments (name, faculty) values
  -- SEET (School of Engineering and Engineering Technology)
  ('Agricultural & Bioresources Engineering', 'SEET'),
  ('Chemical Engineering', 'SEET'),
  ('Civil Engineering', 'SEET'),
  ('Computer Engineering', 'SEET'),
  ('Electrical & Electronics Engineering', 'SEET'),
  ('Mechanical Engineering', 'SEET'),
  ('Mechatronics Engineering', 'SEET'),
  ('Metallurgical & Material Engineering', 'SEET'),
  ('Mining Engineering', 'SEET'),
  ('Petroleum & Gas Engineering', 'SEET'),
  ('Telecommunications Engineering', 'SEET'),

  -- SICT (School of Information and Communication Technology)
  ('Computer Science', 'SICT'),
  ('Cyber Security Science', 'SICT'),
  ('Information Technology', 'SICT'),
  ('Information & Media Technology', 'SICT'),
  ('Library & Information Technology', 'SICT'),

  -- SPS (School of Physical Sciences)
  ('Chemistry', 'SPS'),
  ('Geology', 'SPS'),
  ('Mathematics', 'SPS'),
  ('Physics', 'SPS'),
  ('Statistics', 'SPS'),
  ('Geography', 'SPS'),

  -- SLS (School of Life Sciences)
  ('Biochemistry', 'SLS'),
  ('Microbiology', 'SLS'),
  ('Plant Biology', 'SLS'),
  ('Animal Biology', 'SLS'),
  ('Biotechnology', 'SLS'),

  -- SET (School of Environmental Technology)
  ('Architecture', 'SET'),
  ('Building Technology', 'SET'),
  ('Estate Management & Valuation', 'SET'),
  ('Quantity Surveying', 'SET'),
  ('Surveying & Geoinformatics', 'SET'),
  ('Urban & Regional Planning', 'SET'),

  -- SAAT (School of Agriculture and Agricultural Technology)
  ('Agricultural Economics & Extension Technology', 'SAAT'),
  ('Animal Production', 'SAAT'),
  ('Crop Production', 'SAAT'),
  ('Food Science & Technology', 'SAAT'),
  ('Horticulture', 'SAAT'),
  ('Soil Science & Land Management', 'SAAT'),
  ('Water Resources, Aquaculture & Fisheries Technology', 'SAAT'),

  -- SSTE (School of Science and Technology Education)
  ('Educational Technology', 'SSTE'),
  ('Industrial & Technology Education', 'SSTE'),

  -- Universal Catch-all
  ('Other', '—')
on conflict (name) do nothing;

-- 2. ADD CUSTOM DEPARTMENT FIELD TO PROFILES
alter table public.profiles
  add column if not exists custom_department text;

-- 3. EXPAND SKILL CATEGORIES & SKILLS
insert into public.skill_categories (name, description) values
  ('Hardware & Engineering', 'Embedded systems, electronics, CAD and industrial automation')
on conflict (name) do nothing;

insert into public.skills (name, slug, category_id)
select v.name, v.slug, c.id
from (values
  ('SolidWorks & 3D CAD', 'cad-solidworks', 'Hardware & Engineering'),
  ('Embedded C & Microcontrollers', 'embedded-c', 'Hardware & Engineering'),
  ('PCB & Circuit Design', 'circuit-design', 'Hardware & Engineering'),
  ('IoT & Sensors Integration', 'iot-sensors', 'Hardware & Engineering'),
  ('PLC & Industrial Automation', 'plc-automation', 'Hardware & Engineering'),
  ('Workflow Automation (Zapier/Make)', 'no-code-automation', 'Tools & Platforms'),
  ('Technical Documentation & Writing', 'technical-writing', 'Professional & Soft Skills'),
  ('Health Informatics & EHR', 'health-informatics', 'Data & Analytics'),
  ('Computational Biology & Bioinformatics', 'bioinformatics', 'Data & Analytics'),
  ('Agile & Scrum Methodologies', 'agile-scrum', 'Professional & Soft Skills')
) as v(name, slug, category)
join public.skill_categories c on c.name = v.category
on conflict (slug) do nothing;

-- 4. EXPAND CAREERS
insert into public.careers (name, slug, description) values
  ('CAD / Mechanical Design Specialist', 'cad-mechanical-designer', 'Designs mechanical systems, 3D prototypes, and industrial assemblies using modern CAD tools.'),
  ('IoT & Automation Engineer', 'iot-automation-engineer', 'Builds smart connected hardware, industrial sensor networks, and automated workflows.'),
  ('Health Informatics Specialist', 'health-informatics-specialist', 'Bridges clinical healthcare data and modern digital workflows to optimize patient care systems.'),
  ('Technical Writer', 'technical-writer', 'Translates complex technical architectures, software APIs, and system specifications into clear documentation.')
on conflict (slug) do nothing;

-- 5. MAP SKILLS TO NEW CAREERS
insert into public.career_required_skills (career_id, skill_id, target_rank, weight)
select c.id, s.id, v.target_rank, v.weight
from (values
  -- CAD / Mechanical Design Specialist
  ('cad-mechanical-designer', 'cad-solidworks', 3, 3),
  ('cad-mechanical-designer', 'problem-solving', 3, 3),
  ('cad-mechanical-designer', 'critical-thinking', 2, 2),
  ('cad-mechanical-designer', 'project-management', 2, 2),

  -- IoT & Automation Engineer
  ('iot-automation-engineer', 'iot-sensors', 3, 3),
  ('iot-automation-engineer', 'embedded-c', 3, 3),
  ('iot-automation-engineer', 'python', 2, 2),
  ('iot-automation-engineer', 'plc-automation', 2, 2),
  ('iot-automation-engineer', 'circuit-design', 2, 2),

  -- Health Informatics Specialist
  ('health-informatics-specialist', 'health-informatics', 3, 3),
  ('health-informatics-specialist', 'data-analysis', 3, 3),
  ('health-informatics-specialist', 'sql', 2, 2),
  ('health-informatics-specialist', 'spreadsheets', 3, 3),
  ('health-informatics-specialist', 'bioinformatics', 2, 2),

  -- Technical Writer
  ('technical-writer', 'technical-writing', 3, 3),
  ('technical-writer', 'communication', 3, 3),
  ('technical-writer', 'git', 2, 2),
  ('technical-writer', 'problem-solving', 2, 2)
) as v(career_slug, skill_slug, target_rank, weight)
join public.careers c on c.slug = v.career_slug
join public.skills s on s.slug = v.skill_slug
on conflict (career_id, skill_id) do nothing;

-- 6. DEPARTMENT BASELINE SKILLS TABLE
create table if not exists public.department_baseline_skills (
  department_id bigint references public.departments(id) on delete cascade,
  skill_id bigint references public.skills(id) on delete cascade,
  baseline_rank smallint not null default 1,
  primary key (department_id, skill_id)
);

alter table public.department_baseline_skills enable row level security;

drop policy if exists "department_baseline_skills_readable"
  on public.department_baseline_skills;

create policy "department_baseline_skills_readable"
  on public.department_baseline_skills
  for select
  to authenticated, anon
  using (true);

-- Seed representative transferable baseline skills
insert into public.department_baseline_skills (department_id, skill_id, baseline_rank)
select d.id, s.id, v.baseline_rank
from (values
  ('Mechanical Engineering', 'problem-solving', 2),
  ('Mechatronics Engineering', 'problem-solving', 2),
  ('Electrical & Electronics Engineering', 'problem-solving', 2),
  ('Computer Engineering', 'problem-solving', 2),
  ('Computer Science', 'problem-solving', 2),
  ('Computer Science', 'python', 1),
  ('Cyber Security Science', 'problem-solving', 2),
  ('Statistics', 'statistics', 2),
  ('Statistics', 'spreadsheets', 2),
  ('Mathematics', 'problem-solving', 2),
  ('Biochemistry', 'critical-thinking', 2),
  ('Microbiology', 'critical-thinking', 2)
) as v(dept_name, skill_slug, baseline_rank)
join public.departments d on d.name = v.dept_name
join public.skills s on s.slug = v.skill_slug
on conflict (department_id, skill_id) do nothing;
