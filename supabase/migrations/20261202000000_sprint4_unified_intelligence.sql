-- Sprint 4 Migration: Full Skill Resource Coverage, Level-Aware Learning, Peer Suggestions, RSS/Admin Publishing

-- 1. ENHANCE SKILL_LEARNING_RESOURCES WITH DIFFICULTY & APPROVAL WORKFLOW
alter table public.skill_learning_resources
  add column if not exists difficulty text not null default 'beginner' check (difficulty in ('beginner', 'intermediate', 'advanced')),
  add column if not exists is_approved boolean not null default true,
  add column if not exists submitted_by uuid references public.profiles(id) on delete set null;

drop policy if exists "learning_resources_readable" on public.skill_learning_resources;

create policy "learning_resources_readable"
  on public.skill_learning_resources
  for select
  to authenticated, anon
  using (is_approved = true or auth.uid() = submitted_by or public.is_pilot_admin());

-- 2. SEED REMAINING TAXONOMY SKILLS + INTERMEDIATE MODULES
insert into public.skill_learning_resources (skill_id, resource_type, title, url, provider, estimated_hours, difficulty)
select s.id, v.resource_type, v.title, v.url, v.provider, v.estimated_hours, v.difficulty
from (values
  -- Intermediate / Advanced upgrades for core skills
  ('python', 'video', 'Intermediate Python Programming Course (OOP, Decorators, Generators)', 'https://www.youtube.com/watch?v=HGOBQPFzWKo', 'YouTube (freeCodeCamp)', 5.0, 'intermediate'),
  ('sql', 'guide', 'PostgreSQL Window Functions & Query Optimization Guide', 'https://www.postgresql.org/docs/current/tutorial-window.html', 'PostgreSQL Docs', 2.0, 'intermediate'),
  ('machine-learning', 'video', 'Feature Engineering & Model Tuning in Scikit-Learn', 'https://www.youtube.com/watch?v=0B5eIE_1vpU', 'YouTube (Krish Naik)', 3.0, 'intermediate'),

  -- Programming & Software Engineering
  ('typescript', 'video', 'TypeScript Full Course for Beginners', 'https://www.youtube.com/watch?v=30LWjhZzg50', 'YouTube (freeCodeCamp)', 3.5, 'beginner'),
  ('typescript', 'guide', 'TypeScript Handbook — Everyday Types', 'https://www.typescriptlang.org/docs/handbook/2/everyday-types.html', 'TypeScript Docs', 2.0, 'beginner'),
  ('java', 'video', 'Java Programming for Beginners — Full Course', 'https://www.youtube.com/watch?v=eIrMbAQSU34', 'YouTube (Programming with Mosh)', 2.5, 'beginner'),
  ('java', 'guide', 'Dev.java Official Java Learning Path', 'https://dev.java/learn/', 'Oracle Java', 4.0, 'beginner'),
  ('cpp', 'video', 'C++ Programming Course — Beginner to Advanced', 'https://www.youtube.com/watch?v=8jLOx1hD3_o', 'YouTube (freeCodeCamp)', 6.0, 'beginner'),
  ('cpp', 'guide', 'LearnCpp.com — Structured C++ Tutorials', 'https://www.learncpp.com/', 'LearnCpp', 5.0, 'beginner'),
  ('html-css', 'video', 'HTML & CSS Full Course — Build Responsive Websites', 'https://www.youtube.com/watch?v=G3e-cpL7ofc', 'YouTube (SuperSimpleDev)', 6.0, 'beginner'),
  ('html-css', 'guide', 'MDN Learn Web Development: HTML & CSS', 'https://developer.mozilla.org/en-US/docs/Learn_web_development', 'MDN Web Docs', 4.0, 'beginner'),
  ('nodejs', 'video', 'Node.js and Express.js Full Course', 'https://www.youtube.com/watch?v=Oe421EPjeBE', 'YouTube (freeCodeCamp)', 4.5, 'beginner'),
  ('nodejs', 'guide', 'Node.js Official Getting Started Guide', 'https://nodejs.org/en/learn/getting-started/introduction-to-nodejs', 'Node.js Docs', 2.5, 'beginner'),
  ('rest-apis', 'video', 'APIs for Beginners — How to Use & Build REST APIs', 'https://www.youtube.com/watch?v=GZvSYJDk-us', 'YouTube (freeCodeCamp)', 2.5, 'beginner'),
  ('rest-apis', 'guide', 'RESTful API Design Best Practices Guide', 'https://restfulapi.net/', 'RESTfulAPI.net', 2.0, 'beginner'),
  ('relational-databases', 'video', 'Database Design Course — Normalization & ER Diagrams', 'https://www.youtube.com/watch?v=ztHopE5Wnpc', 'YouTube (freeCodeCamp)', 3.0, 'beginner'),
  ('relational-databases', 'guide', 'PostgreSQL Official Tutorial & Schema Design', 'https://www.postgresql.org/docs/current/tutorial.html', 'PostgreSQL Docs', 3.0, 'beginner'),
  ('software-testing', 'video', 'Software Testing & Unit Testing Crash Course', 'https://www.youtube.com/watch?v=u6QfIXgjwGQ', 'YouTube (freeCodeCamp)', 2.0, 'intermediate'),
  ('software-testing', 'guide', 'Martin Fowler — Practical Test Pyramid', 'https://martinfowler.com/articles/practical-test-pyramid.html', 'MartinFowler.com', 1.5, 'intermediate'),
  ('system-design', 'video', 'System Design for Beginners — Architecture Fundamentals', 'https://www.youtube.com/watch?v=m8Icp_Cid5o', 'YouTube (freeCodeCamp)', 2.0, 'intermediate'),
  ('system-design', 'guide', 'System Design Primer — Scalability & Caching', 'https://github.com/donnemartin/system-design-primer', 'GitHub Open Source', 4.0, 'intermediate'),
  ('oop', 'video', 'Object-Oriented Programming (OOP) Explained Clearly', 'https://www.youtube.com/watch?v=pTB0EiLXUC8', 'YouTube (Mosh)', 1.5, 'beginner'),
  ('oop', 'guide', 'Real Python — Object-Oriented Programming Guide', 'https://realpython.com/python3-object-oriented-programming/', 'Real Python', 2.0, 'beginner'),
  ('dsa', 'video', 'Data Structures & Algorithms Full Course', 'https://www.youtube.com/watch?v=8hly31xKli0', 'YouTube (freeCodeCamp)', 5.0, 'intermediate'),
  ('dsa', 'guide', 'NeetCode & Big-O Algorithm Roadmap', 'https://neetcode.io/roadmap', 'NeetCode', 4.0, 'intermediate'),
  ('mobile-development', 'video', 'React Native / Flutter Mobile App Crash Course', 'https://www.youtube.com/watch?v=VPvVD8t02U8', 'YouTube (freeCodeCamp)', 4.0, 'beginner'),
  ('mobile-development', 'guide', 'Flutter Official Get Started Documentation', 'https://docs.flutter.dev/get-started/codelab', 'Flutter Docs', 2.5, 'beginner'),

  -- Data & Analytics
  ('data-visualization', 'video', 'Data Visualization with Matplotlib, Seaborn & Plotly', 'https://www.youtube.com/watch?v=a9UrKTVEeZA', 'YouTube (freeCodeCamp)', 2.5, 'beginner'),
  ('data-visualization', 'guide', 'Kaggle Data Visualization Micro-Course', 'https://www.kaggle.com/learn/data-visualization', 'Kaggle Learn', 2.5, 'beginner'),
  ('spreadsheets', 'video', 'Microsoft Excel Tutorial for Beginners — Full Course', 'https://www.youtube.com/watch?v=Vl0H-qTclOg', 'YouTube (freeCodeCamp)', 2.5, 'beginner'),
  ('spreadsheets', 'guide', 'ExcelJet Formulas & Pivot Tables Guide', 'https://exceljet.net/formulas', 'ExcelJet', 2.0, 'beginner'),
  ('data-cleaning', 'video', 'Data Cleaning in Python & Pandas Tutorial', 'https://www.youtube.com/watch?v=bDhvFS4_l88', 'YouTube (Alex The Analyst)', 1.5, 'beginner'),
  ('data-cleaning', 'guide', 'Kaggle Data Cleaning Micro-Course', 'https://www.kaggle.com/learn/data-cleaning', 'Kaggle Learn', 2.5, 'beginner'),
  ('eda', 'video', 'Exploratory Data Analysis (EDA) in Python Project', 'https://www.youtube.com/watch?v=Liv6eeb1VfE', 'YouTube (Alex The Analyst)', 1.5, 'intermediate'),
  ('eda', 'guide', 'NIST Engineering Statistics Handbook: EDA', 'https://www.itl.nist.gov/div898/handbook/eda/eda.htm', 'NIST', 2.5, 'intermediate'),
  ('business-intelligence', 'video', 'Power BI Full Course for Beginners', 'https://www.youtube.com/watch?v=AGrl-H87pRU', 'YouTube (Alex The Analyst)', 3.5, 'beginner'),
  ('business-intelligence', 'guide', 'Microsoft Learn: Get Started with Power BI', 'https://learn.microsoft.com/en-us/training/powerplatform/power-bi', 'Microsoft Learn', 3.0, 'beginner'),
  ('data-storytelling', 'video', 'Storytelling with Data — How to Present Insights', 'https://www.youtube.com/watch?v=8EMW7io4rSI', 'YouTube (Google)', 1.0, 'intermediate'),
  ('data-storytelling', 'guide', 'Storytelling with Data Official Blog & Guides', 'https://www.storytellingwithdata.com/blog', 'Storytelling with Data', 1.5, 'intermediate'),
  ('ab-testing', 'video', 'A/B Testing & Experimentation Crash Course', 'https://www.youtube.com/watch?v=zFMgpxG-chM', 'YouTube (Udacity)', 1.5, 'intermediate'),
  ('ab-testing', 'guide', 'Evan Miller — How Not To Run an A/B Test', 'https://www.evanmiller.org/how-not-to-run-an-ab-test.html', 'Evan Miller', 1.0, 'intermediate'),
  ('bioinformatics', 'video', 'Bioinformatics for Beginners — Python & Genomic Data', 'https://www.youtube.com/watch?v=oC48q9_3m1k', 'YouTube (freeCodeCamp)', 3.0, 'beginner'),
  ('bioinformatics', 'guide', 'Biopython Official Tutorial & Cookbook', 'https://biopython.org/DIST/docs/tutorial/Tutorial.html', 'Biopython Docs', 3.0, 'beginner'),

  -- Machine Learning & AI
  ('deep-learning', 'video', 'Deep Learning Crash Course for Beginners', 'https://www.youtube.com/watch?v=VyWAvY2CF9c', 'YouTube (freeCodeCamp)', 2.0, 'intermediate'),
  ('deep-learning', 'guide', 'Fast.ai Practical Deep Learning for Coders', 'https://course.fast.ai/', 'Fast.ai', 5.0, 'intermediate'),
  ('nlp', 'video', 'Natural Language Processing (NLP) with Python & HuggingFace', 'https://www.youtube.com/watch?v=dIUTsFT2MeQ', 'YouTube (freeCodeCamp)', 3.0, 'intermediate'),
  ('nlp', 'guide', 'Hugging Face NLP Course (Free Online)', 'https://huggingface.co/learn/nlp-course', 'Hugging Face', 4.0, 'intermediate'),
  ('computer-vision', 'video', 'OpenCV & Computer Vision Full Course with Python', 'https://www.youtube.com/watch?v=oXlwWbU8l2o', 'YouTube (freeCodeCamp)', 3.5, 'intermediate'),
  ('computer-vision', 'guide', 'PyImageSearch OpenCV & Vision Tutorials', 'https://pyimagesearch.com/start-here/', 'PyImageSearch', 3.0, 'intermediate'),
  ('mlops', 'video', 'MLOps Course — Build, Deploy & Monitor ML Models', 'https://www.youtube.com/watch?v=9BgIDqAzfuA', 'YouTube (freeCodeCamp)', 3.0, 'advanced'),
  ('mlops', 'guide', 'Made With ML — MLOps & Production Engineering', 'https://madewithml.com/', 'Made With ML', 4.0, 'advanced'),
  ('feature-engineering', 'video', 'Feature Engineering for Machine Learning', 'https://www.youtube.com/watch?v=6WDFfaYtN6s', 'YouTube (Krish Naik)', 2.0, 'intermediate'),
  ('feature-engineering', 'guide', 'Kaggle Feature Engineering Micro-Course', 'https://www.kaggle.com/learn/feature-engineering', 'Kaggle Learn', 3.0, 'intermediate'),
  ('model-evaluation', 'video', 'Confusion Matrix, ROC-AUC, Precision & Recall Explained', 'https://www.youtube.com/watch?v=4jRBRDbJemM', 'YouTube (StatQuest)', 1.0, 'intermediate'),
  ('model-evaluation', 'guide', 'Scikit-Learn Model Evaluation & Scoring Guide', 'https://scikit-learn.org/stable/modules/model_evaluation.html', 'Scikit-Learn Docs', 2.0, 'intermediate'),
  ('dl-frameworks', 'video', 'PyTorch for Deep Learning & Machine Learning — Full Course', 'https://www.youtube.com/watch?v=V_xro1bcAuA', 'YouTube (freeCodeCamp)', 5.0, 'intermediate'),
  ('dl-frameworks', 'guide', 'PyTorch Official 60-Minute Blitz Tutorial', 'https://pytorch.org/tutorials/beginner/deep_learning_60min_blitz.html', 'PyTorch Docs', 1.5, 'intermediate'),
  ('llms', 'video', 'Intro to Large Language Models (Andrej Karpathy)', 'https://www.youtube.com/watch?v=zjkBMFhNj_g', 'YouTube (Andrej Karpathy)', 1.0, 'beginner'),
  ('llms', 'guide', 'Google Gemini API & LLM Developer Docs', 'https://ai.google.dev/gemini-api/docs', 'Google AI Docs', 2.0, 'intermediate'),
  ('prompt-engineering', 'video', 'Prompt Engineering Course for Developers', 'https://www.youtube.com/watch?v=_ZvnD73m40o', 'YouTube (freeCodeCamp)', 1.5, 'beginner'),
  ('prompt-engineering', 'guide', 'OpenAI & Anthropic Prompt Engineering Guide', 'https://www.promptingguide.ai/', 'PromptingGuide.ai', 2.0, 'beginner'),
  ('generative-ai', 'video', 'Generative AI Full Course — RAG, Agents & Embeddings', 'https://www.youtube.com/watch?v=mEsleV16qdo', 'YouTube (freeCodeCamp)', 3.0, 'intermediate'),
  ('generative-ai', 'guide', 'Google Generative AI Learning Path', 'https://www.cloudskillsboost.google/paths/118', 'Google Cloud', 3.0, 'beginner'),

  -- Design & UX
  ('ui-design', 'video', 'UI Design Principles — Visual Hierarchy, Color & Typography', 'https://www.youtube.com/watch?v=c9Wg6Cb_YlU', 'YouTube (freeCodeCamp)', 2.0, 'beginner'),
  ('ui-design', 'guide', 'Refactoring UI & Design Fundamentals', 'https://lawsofux.com/', 'Laws of UX', 1.5, 'beginner'),
  ('wireframing', 'video', 'Wireframing & Low-Fidelity Prototyping Tutorial', 'https://www.youtube.com/watch?v=qpH7-KFWZRI', 'YouTube (CareerFoundry)', 1.0, 'beginner'),
  ('wireframing', 'guide', 'Figma Guide to Wireframing', 'https://www.figma.com/resource-library/what-is-wireframing/', 'Figma Library', 1.0, 'beginner'),
  ('design-systems', 'video', 'How to Build a Design System in Figma', 'https://www.youtube.com/watch?v=RYDiDpW2VkM', 'YouTube (Figma)', 1.5, 'intermediate'),
  ('design-systems', 'guide', 'Design Systems Repo & Tokens Guide', 'https://designsystems.com/', 'Figma DesignSystems', 2.0, 'intermediate'),
  ('interaction-design', 'video', 'Micro-interactions & Prototyping in Figma', 'https://www.youtube.com/watch?v=6t_dYhXyYjI', 'YouTube (DesignCourse)', 1.5, 'intermediate'),
  ('interaction-design', 'guide', 'Interaction Design Foundation — IxD Basics', 'https://www.interaction-design.org/literature/topics/interaction-design', 'IxDF', 1.5, 'beginner'),
  ('usability-testing', 'video', 'How to Run a Usability Test Session', 'https://www.youtube.com/watch?v=0YL0xoSmyZI', 'YouTube (NNgroup)', 1.0, 'beginner'),
  ('usability-testing', 'guide', 'Usability.gov Testing Methods & Scripts', 'https://www.nngroup.com/articles/usability-testing-101/', 'NN/g', 1.5, 'beginner'),
  ('information-architecture', 'video', 'Information Architecture & Card Sorting Explained', 'https://www.youtube.com/watch?v=O94kYyzqvqs', 'YouTube (NNgroup)', 1.0, 'beginner'),
  ('information-architecture', 'guide', 'Complete Beginner Guide to Information Architecture', 'https://www.uxbooth.com/articles/complete-beginners-guide-to-information-architecture/', 'UX Booth', 1.5, 'beginner'),
  ('visual-design', 'video', 'Graphic & Visual Design Fundamentals', 'https://www.youtube.com/watch?v=YqQx75OPRa0', 'YouTube (GCFLearnFree)', 1.0, 'beginner'),
  ('visual-design', 'guide', 'Canva Design School — Visual Principles', 'https://www.canva.com/designschool/', 'Canva Design School', 2.0, 'beginner'),
  ('user-journey-mapping', 'video', 'Customer & User Journey Mapping 101', 'https://www.youtube.com/watch?v=mSxpVRo3BLg', 'YouTube (NNgroup)', 1.0, 'beginner'),
  ('user-journey-mapping', 'guide', 'NN/g Journey Mapping Step-by-Step Guide', 'https://www.nngroup.com/articles/journey-mapping-101/', 'NN/g', 1.5, 'beginner'),

  -- Marketing & Growth
  ('digital-marketing', 'video', 'Digital Marketing Full Course for Beginners', 'https://www.youtube.com/watch?v=nU-IIXBWlS4', 'YouTube (Simplilearn)', 4.0, 'beginner'),
  ('digital-marketing', 'guide', 'Google Digital Garage — Fundamentals of Digital Marketing', 'https://skillshop.exceedlms.com/student/collection/654330-digital-marketing', 'Google Skillshop', 4.0, 'beginner'),
  ('content-marketing', 'video', 'Content Marketing Strategy Full Course', 'https://www.youtube.com/watch?v=0R_3iM1z4-8', 'YouTube (Ahrefs)', 2.0, 'beginner'),
  ('content-marketing', 'guide', 'HubSpot Content Marketing Certification Guide', 'https://academy.hubspot.com/courses/content-marketing', 'HubSpot Academy', 3.0, 'beginner'),
  ('seo', 'video', 'SEO Full Course for Beginners', 'https://www.youtube.com/watch?v=xsVTqzratPs', 'YouTube (Ahrefs)', 2.0, 'beginner'),
  ('seo', 'guide', 'Google Search Central SEO Starter Guide', 'https://developers.google.com/search/docs/fundamentals/seo-starter-guide', 'Google Search Docs', 2.0, 'beginner'),
  ('social-media-marketing', 'video', 'Social Media Marketing Strategy Course', 'https://www.youtube.com/watch?v=I2pwcAVonKI', 'YouTube (HubSpot)', 2.0, 'beginner'),
  ('social-media-marketing', 'guide', 'Buffer Social Media Marketing Library', 'https://buffer.com/library/social-media-marketing/', 'Buffer', 1.5, 'beginner'),
  ('email-marketing', 'video', 'Email Marketing Strategy & Automation Tutorial', 'https://www.youtube.com/watch?v=521Z1l0qX0w', 'YouTube (HubSpot)', 1.5, 'beginner'),
  ('email-marketing', 'guide', 'Mailchimp Email Marketing Field Guide', 'https://mailchimp.com/resources/email-marketing-field-guide/', 'Mailchimp', 1.5, 'beginner'),
  ('copywriting', 'video', 'Copywriting for Beginners — Write Copy That Converts', 'https://www.youtube.com/watch?v=8sJ_lV83W4Y', 'YouTube (Ahrefs)', 1.5, 'beginner'),
  ('copywriting', 'guide', 'Copyhackers Conversion Copywriting Guide', 'https://copyhackers.com/conversion-copywriting/', 'Copyhackers', 2.0, 'beginner'),
  ('paid-advertising', 'video', 'Google Ads & Meta Ads Crash Course', 'https://www.youtube.com/watch?v=4aN0e0W8fH8', 'YouTube (Surfside PPC)', 2.5, 'beginner'),
  ('paid-advertising', 'guide', 'Google Skillshop Ads Certification', 'https://skillshop.withgoogle.com/', 'Google Skillshop', 3.0, 'beginner'),
  ('marketing-analytics', 'video', 'Marketing Analytics & Attribution Fundamentals', 'https://www.youtube.com/watch?v=4x4vY8r2s4I', 'YouTube (Analytics Mania)', 1.5, 'intermediate'),
  ('marketing-analytics', 'guide', 'Mixpanel & Amplitude Product/Marketing Analytics Guide', 'https://amplitude.com/blog/marketing-analytics', 'Amplitude', 1.5, 'intermediate'),
  ('google-analytics', 'video', 'Google Analytics 4 (GA4) Full Tutorial', 'https://www.youtube.com/watch?v=xiE_W83mZ1c', 'YouTube (Analytics Mania)', 2.0, 'beginner'),
  ('google-analytics', 'guide', 'Google Analytics Academy (Skillshop)', 'https://skillshop.exceedlms.com/student/catalog/list?category_ids=6431-google-analytics-4', 'Google Skillshop', 2.5, 'beginner'),
  ('brand-strategy', 'video', 'Brand Strategy Fundamentals — Positioning & Identity', 'https://www.youtube.com/watch?v=zL0X4p5o3oE', 'YouTube (The Futur)', 1.5, 'beginner'),
  ('brand-strategy', 'guide', 'HubSpot Brand Strategy Playbook', 'https://blog.hubspot.com/marketing/brand-strategy', 'HubSpot', 1.5, 'beginner'),
  ('crm-tools', 'video', 'HubSpot CRM Full Beginner Tutorial', 'https://www.youtube.com/watch?v=vP8n4B_sS2o', 'YouTube (HubSpot)', 1.5, 'beginner'),
  ('crm-tools', 'guide', 'HubSpot CRM Academy Getting Started', 'https://academy.hubspot.com/', 'HubSpot Academy', 2.0, 'beginner'),

  -- Tools & Platforms
  ('jupyter', 'video', 'Jupyter Notebook Complete Tutorial for Data Science', 'https://www.youtube.com/watch?v=HW29067qVWk', 'YouTube (Corey Schafer)', 1.0, 'beginner'),
  ('jupyter', 'guide', 'Project Jupyter Official Documentation', 'https://docs.jupyter.org/en/latest/', 'Jupyter Docs', 1.0, 'beginner'),

  -- Professional & Soft Skills
  ('communication', 'video', 'Effective Technical & Workplace Communication', 'https://www.youtube.com/watch?v=HAnw168huqA', 'YouTube (Stanford GSB)', 1.0, 'beginner'),
  ('communication', 'guide', 'Google Engineering Practices — Clear Writing & Reviews', 'https://developers.google.com/tech-writing/one', 'Google Developers', 1.5, 'beginner'),
  ('teamwork', 'video', 'High-Performing Engineering & Product Collaboration', 'https://www.youtube.com/watch?v=4Z3p9zT6p9I', 'YouTube (Atlassian)', 1.0, 'beginner'),
  ('teamwork', 'guide', 'Atlassian Team Playbook — Collaboration Rituals', 'https://www.atlassian.com/team-playbook', 'Atlassian', 1.5, 'beginner'),
  ('problem-solving', 'video', 'First Principles & Structured Problem Solving', 'https://www.youtube.com/watch?v=NV3sBlRgzTI', 'YouTube (TED/Framework)', 1.0, 'beginner'),
  ('problem-solving', 'guide', 'Bulletproof Problem Solving — 7-Step Framework', 'https://www.mindtools.com/a4wo118/the-7-step-problem-solving-process', 'MindTools', 1.0, 'beginner'),
  ('critical-thinking', 'video', 'Critical Thinking & Decision Making Skills', 'https://www.youtube.com/watch?v=dItUGF8GdTw', 'YouTube (TED-Ed)', 1.0, 'beginner'),
  ('critical-thinking', 'guide', 'Farnam Street — Mental Models for Clear Thinking', 'https://fs.blog/mental-models/', 'Farnam Street', 2.0, 'beginner'),
  ('leadership', 'video', 'Student & Technical Leadership Fundamentals', 'https://www.youtube.com/watch?v=lmyZMtPVodo', 'YouTube (Simon Sinek)', 1.0, 'beginner'),
  ('leadership', 'guide', 'The Staff Engineer & Technical Leadership Path', 'https://staffeng.com/guides/', 'StaffEng', 2.0, 'intermediate'),
  ('project-management', 'video', 'Project Management Full Course (Google PM Basics)', 'https://www.youtube.com/watch?v=rck3MnC7OXA', 'YouTube (Google Career Certs)', 2.0, 'beginner'),
  ('project-management', 'guide', 'Atlassian Project Management Guide', 'https://www.atlassian.com/work-management/project-management', 'Atlassian', 1.5, 'beginner'),
  ('presentation-skills', 'video', 'How to Give a Great Technical Demo or Pitch', 'https://www.youtube.com/watch?v=Unzc731iCUY', 'YouTube (MIT OpenCourseWare)', 1.0, 'beginner'),
  ('presentation-skills', 'guide', 'Y Combinator Guide to Clear Pitching', 'https://www.ycombinator.com/library/4b-how-to-design-a-better-pitch-deck', 'Y Combinator', 1.0, 'beginner'),
  ('time-management', 'video', 'Time Management & Deep Work for Students & Builders', 'https://www.youtube.com/watch?v=iONDebHX9qk', 'YouTube (Ali Abdaal)', 1.0, 'beginner'),
  ('time-management', 'guide', 'Todoist Productivity Methods & Time Blocking', 'https://todoist.com/productivity-methods', 'Todoist Guides', 1.0, 'beginner'),
  ('stakeholder-management', 'video', 'Stakeholder Alignment & Managing Expectations', 'https://www.youtube.com/watch?v=7fP_J8x_0tM', 'YouTube (PMO)', 1.0, 'intermediate'),
  ('stakeholder-management', 'guide', 'ProductPlan Stakeholder Management Guide', 'https://www.productplan.com/glossary/stakeholder-management/', 'ProductPlan', 1.0, 'beginner'),
  ('adaptability', 'video', 'Learning How to Learn & Career Adaptability', 'https://www.youtube.com/watch?v=O96fE1E-rf8', 'YouTube (Barbara Oakley)', 1.0, 'beginner'),
  ('adaptability', 'guide', 'Farnam Street — Continuous Learning Systems', 'https://fs.blog/learning/', 'Farnam Street', 1.0, 'beginner'),
  ('agile-scrum', 'video', 'Agile & Scrum in 20 Minutes — Complete Overview', 'https://www.youtube.com/watch?v=Z9QbYZh1YXY', 'YouTube (Simplilearn)', 1.0, 'beginner'),
  ('agile-scrum', 'guide', 'The Official Scrum Guide & Agile Manifesto', 'https://scrumguides.org/scrum-guide.html', 'ScrumGuides.org', 1.0, 'beginner')
) as v(skill_slug, resource_type, title, url, provider, estimated_hours, difficulty)
join public.skills s on s.slug = v.skill_slug
on conflict (skill_id, url) do nothing;

-- 3. UPGRADE SYNC_FEED_OPPORTUNITIES TO SUPPORT RSS, ADMIN, AND DEPARTMENT TAGS
create or replace function public.sync_feed_opportunities(postings jsonb) returns integer
language plpgsql security invoker set search_path=public as $$
declare
  posting jsonb;
  tag jsonb;
  career text;
  dept text;
  oid uuid;
  total integer := 0;
begin
  if coalesce(jsonb_typeof(postings), 'null') <> 'array' or jsonb_array_length(postings) > 500 then
    raise exception 'Expected at most 500 postings';
  end if;

  for posting in select value from jsonb_array_elements(postings) loop
    if coalesce(posting->>'source', '') not in ('remotive', 'remoteok', 'jobicy', 'greenhouse', 'lever', 'rss', 'admin')
       or coalesce(posting->>'external_id', '') = '' then
      raise exception 'Invalid feed identity';
    end if;
    if coalesce(posting->>'url', '') !~ '^https://[^/]+/' then
      raise exception 'HTTPS source URL required';
    end if;

    insert into opportunities (
      slug, title, category, organization, description, url, location,
      is_remote, source, external_id, posted_at, deadline, fetched_at, tags, is_active
    )
    values (
      posting->>'slug',
      posting->>'title',
      (posting->>'category')::opportunity_category,
      posting->>'organization',
      posting->>'description',
      posting->>'url',
      posting->>'location',
      coalesce((posting->>'is_remote')::boolean, false),
      posting->>'source',
      posting->>'external_id',
      nullif(posting->>'posted_at', '')::timestamptz,
      nullif(posting->>'deadline', '')::date,
      now(),
      (posting->'tags')::text,
      true
    )
    on conflict (source, external_id) where external_id is not null do update set
      title = excluded.title,
      category = excluded.category,
      organization = excluded.organization,
      description = excluded.description,
      url = excluded.url,
      location = excluded.location,
      is_remote = excluded.is_remote,
      posted_at = excluded.posted_at,
      deadline = excluded.deadline,
      fetched_at = now(),
      tags = excluded.tags,
      is_active = true
    returning id into oid;

    delete from opportunity_skills where opportunity_id = oid;
    for tag in select value from jsonb_array_elements(coalesce(posting->'skill_tags', '[]'::jsonb)) loop
      insert into opportunity_skills (opportunity_id, skill_id, weight)
      select oid, id, (tag->>'weight')::smallint
      from skills where slug = tag->>'slug'
      on conflict do nothing;
    end loop;

    delete from opportunity_careers where opportunity_id = oid;
    for career in select jsonb_array_elements_text(coalesce(posting->'career_tags', '[]'::jsonb)) loop
      insert into opportunity_careers (opportunity_id, career_id)
      select oid, id from careers where slug = career
      on conflict do nothing;
    end loop;

    delete from opportunity_departments where opportunity_id = oid;
    for dept in select jsonb_array_elements_text(coalesce(posting->'department_tags', '[]'::jsonb)) loop
      insert into opportunity_departments (opportunity_id, department_id)
      select oid, id from departments where lower(name) = lower(dept)
      on conflict do nothing;
    end loop;

    total := total + 1;
  end loop;

  update public.opportunities set is_active = false
  where source in ('remotive', 'remoteok', 'jobicy', 'greenhouse', 'lever', 'rss')
    and is_active and fetched_at < now() - interval '45 days';

  return total;
end $$;

-- 4. ADMIN PASTE & PUBLISH OPPORTUNITY RPC
create or replace function public.admin_publish_opportunity(
  p_title text,
  p_organization text,
  p_category text,
  p_url text,
  p_description text,
  p_location text default 'Remote',
  p_is_remote boolean default true,
  p_deadline date default null,
  p_skill_slugs text[] default '{}',
  p_career_slugs text[] default '{}'
) returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  oid uuid;
  gen_slug text;
begin
  if not public.is_pilot_admin() then
    raise exception 'Admin access required';
  end if;
  if coalesce(trim(p_title), '') = '' or coalesce(trim(p_url), '') !~ '^https?://[^/]+' then
    raise exception 'Valid title and URL required';
  end if;

  gen_slug := 'admin-' || substr(md5(p_title || p_url || now()::text), 1, 16);

  insert into public.opportunities (
    slug, title, category, organization, description, url, location,
    is_remote, source, external_id, posted_at, deadline, fetched_at, is_active
  )
  values (
    gen_slug,
    trim(p_title),
    coalesce(nullif(p_category, ''), 'internship')::opportunity_category,
    coalesce(nullif(trim(p_organization), ''), 'Partner Organization'),
    trim(p_description),
    trim(p_url),
    coalesce(nullif(trim(p_location), ''), 'Nigeria'),
    coalesce(p_is_remote, true),
    'admin',
    gen_slug,
    now(),
    p_deadline,
    now(),
    true
  )
  returning id into oid;

  insert into public.opportunity_skills (opportunity_id, skill_id, weight)
  select oid, s.id, 2
  from public.skills s
  where s.slug = any(coalesce(p_skill_slugs, '{}'))
  on conflict do nothing;

  insert into public.opportunity_careers (opportunity_id, career_id)
  select oid, c.id
  from public.careers c
  where c.slug = any(coalesce(p_career_slugs, '{}'))
  on conflict do nothing;

  return oid;
end $$;

revoke all on function public.admin_publish_opportunity(text, text, text, text, text, text, boolean, date, text[], text[]) from public, anon;
grant execute on function public.admin_publish_opportunity(text, text, text, text, text, text, boolean, date, text[], text[]) to authenticated;

-- 5. STUDENT PEER-SUGGESTED RESOURCE & ADMIN REVIEW RPCS
create or replace function public.suggest_learning_resource(
  p_skill_id bigint,
  p_resource_type text,
  p_title text,
  p_url text,
  p_provider text default 'Community',
  p_difficulty text default 'beginner'
) returns bigint
language plpgsql
security invoker
set search_path = public
as $$
declare
  caller uuid := auth.uid();
  rid bigint;
begin
  if caller is null then
    raise exception 'Authentication required';
  end if;
  if p_resource_type not in ('video', 'guide') then
    raise exception 'Invalid resource type';
  end if;
  if coalesce(trim(p_url), '') !~ '^https?://[^/]+' then
    raise exception 'Valid URL required';
  end if;

  insert into public.skill_learning_resources (
    skill_id, resource_type, title, url, provider, estimated_hours, difficulty, is_approved, submitted_by
  )
  values (
    p_skill_id, p_resource_type, trim(p_title), trim(p_url),
    coalesce(nullif(trim(p_provider), ''), 'Community'), 1.5,
    case when p_difficulty in ('beginner', 'intermediate', 'advanced') then p_difficulty else 'beginner' end,
    false, caller
  )
  on conflict (skill_id, url) do update set title = excluded.title
  returning id into rid;

  return rid;
end $$;

revoke all on function public.suggest_learning_resource(bigint, text, text, text, text, text) from public, anon;
grant execute on function public.suggest_learning_resource(bigint, text, text, text, text, text) to authenticated;

create or replace function public.review_learning_resource(
  p_resource_id bigint,
  p_approve boolean
) returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.is_pilot_admin() then
    raise exception 'Admin access required';
  end if;
  if p_approve then
    update public.skill_learning_resources set is_approved = true where id = p_resource_id;
  else
    delete from public.skill_learning_resources where id = p_resource_id and is_approved = false;
  end if;
end $$;

revoke all on function public.review_learning_resource(bigint, boolean) from public, anon;
grant execute on function public.review_learning_resource(bigint, boolean) to authenticated;
