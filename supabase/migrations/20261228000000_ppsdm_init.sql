-- PPSDM KMITS: skema database lengkap untuk proyek Supabase baru.
-- Semua tabel memakai Row Level Security.

create schema if not exists private;
revoke all on schema private from public, anon;
grant usage on schema private to authenticated, anon;

-- Email non-ITS yang boleh mendaftar
create table private.allowed_emails (email text primary key check (email = lower(email)));
insert into private.allowed_emails values ('hmmits2025@gmail.com');
alter table private.allowed_emails enable row level security;
-- Admin ditetapkan per akun, tidak pernah otomatis dari alamat email
create table private.admins (user_id uuid primary key references auth.users(id) on delete cascade, created_at timestamptz not null default now());
alter table private.admins enable row level security;

create function private.is_admin() returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from private.admins where user_id = auth.uid())
$$;
create function public.is_admin() returns boolean language sql stable security invoker set search_path = '' as $$ select private.is_admin() $$;
revoke all on function private.is_admin() from public; grant execute on function private.is_admin() to authenticated, anon;

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  user_id uuid generated always as (id) stored unique,
  email text, full_name text, nrp text, nim text, department text, faculty text, study_program text,
  semester int, year_level int, bio text, phone text, avatar_url text,
  xp int not null default 0, total_xp int not null default 0, total_points int not null default 0,
  level int not null default 1, current_streak int not null default 0, streak_days int not null default 0,
  badges jsonb not null default '[]',
  created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
alter table public.profiles enable row level security;
create policy "profil sendiri atau admin: baca" on public.profiles for select to authenticated using (id = (select auth.uid()) or (select private.is_admin()));
create policy "profil sendiri: ubah" on public.profiles for update to authenticated using (id = (select auth.uid())) with check (id = (select auth.uid()));

create function private.sync_xp() returns trigger language plpgsql set search_path = '' as $$
begin
  if new.xp is distinct from old.xp then new.total_xp := new.xp; else new.xp := new.total_xp; end if;
  new.total_points := new.xp; new.updated_at := now(); return new;
end $$;
create trigger sync_xp before update on public.profiles for each row execute function private.sync_xp();

-- Pendaftaran hanya untuk email ITS atau email admin
create function private.check_signup() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if lower(coalesce(new.email,'')) like '%@student.its.ac.id'
     or exists (select 1 from private.allowed_emails where email = lower(new.email)) then return new; end if;
  raise exception 'Hanya email @student.its.ac.id yang dapat mendaftar';
end $$;
create trigger check_signup before insert or update of email on auth.users for each row execute function private.check_signup();

create function private.handle_new_user() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  insert into public.profiles (id, email, full_name, nrp, department)
  values (new.id, new.email, left(new.raw_user_meta_data->>'full_name',100), left(new.raw_user_meta_data->>'nrp',20), left(new.raw_user_meta_data->>'department',100));
  insert into public.dimension_scores (user_id) values (new.id);
  return new;
end $$;

create view public.user_profiles with (security_invoker = true) as select * from public.profiles;
create view public.users with (security_invoker = true) as select id, faculty, year_level from public.profiles;
create view public.user_xp with (security_invoker = true) as select id, user_id, full_name, avatar_url, total_xp, level, (level*level*100) as xp_to_next_level from public.profiles;

create table public.activities (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  type text,
  title text,
  description text,
  xp_earned int default 0,
  metadata jsonb default '{}',
  related_entity_type text,
  related_entity_id uuid,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.activities enable row level security;
create index on public.activities (user_id, created_at desc);
create policy "milik sendiri" on public.activities for all to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create table public.goals (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  title text not null,
  description text,
  category text,
  dimension text,
  target_dimension text,
  status text default 'active',
  progress int default 0,
  priority int default 3,
  target_value numeric,
  current_value numeric default 0,
  unit text,
  deadline_date date,
  target_date timestamptz,
  milestones jsonb default '[]',
  completed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.goals enable row level security;
create index on public.goals (user_id, created_at desc);
create policy "milik sendiri" on public.goals for all to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create table public.tasks (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  goal_id uuid references public.goals(id) on delete set null,
  title text not null,
  description text,
  scheduled_start timestamptz,
  scheduled_end timestamptz,
  estimated_duration_minutes int,
  energy_level_required text,
  focus_level_required text,
  tags text[],
  status text default 'pending',
  completed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.tasks enable row level security;
create index on public.tasks (user_id, created_at desc);
create index on public.tasks (goal_id);
create policy "milik sendiri" on public.tasks for all to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create table public.dimension_scores (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null unique references auth.users(id) on delete cascade,
  cognitive int default 0,
  emotional int default 0,
  spiritual int default 0,
  physical int default 0,
  creative int default 0,
  professional int default 0,
  leadership int default 0,
  financial int default 0,
  environmental int default 0,
  overall_index int generated always as ((cognitive+emotional+spiritual+physical+creative+professional+leadership+financial+environmental)/9) stored,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.dimension_scores enable row level security;
create policy "milik sendiri" on public.dimension_scores for all to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create table public.assessments (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  domain text,
  dimension text,
  title text,
  score numeric,
  scores jsonb default '{}',
  profile_analysis jsonb default '{}',
  recommendations jsonb default '{}',
  validity_checks jsonb default '{}',
  responses jsonb default '{}',
  metadata jsonb default '{}',
  completed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.assessments enable row level security;
create index on public.assessments (user_id, created_at desc);
create policy "milik sendiri" on public.assessments for all to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create table public.assessment_results (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  dimension text not null,
  score numeric not null,
  percentile numeric,
  category text,
  responses jsonb default '{}',
  subdimensions jsonb,
  completed_at timestamptz default now(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.assessment_results enable row level security;
create index on public.assessment_results (user_id, created_at desc);
create policy "milik sendiri" on public.assessment_results for all to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create table public.assessment_sessions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  session_type text default 'initial',
  status text default 'in-progress',
  started_at timestamptz default now(),
  completed_at timestamptz,
  scores_snapshot jsonb default '{}',
  dimension_scores jsonb default '{}',
  overall_score numeric default 0,
  total_questions int default 0,
  answered_questions int default 0,
  current_question int default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.assessment_sessions enable row level security;
create index on public.assessment_sessions (user_id, created_at desc);
create policy "milik sendiri" on public.assessment_sessions for all to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create table public.holistic_assessments (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  dimension_id int,
  dimension_slug text,
  composite_score numeric,
  subdimension_scores jsonb,
  percentile numeric,
  level text,
  confidence_interval jsonb,
  reliability_index numeric,
  strengths jsonb,
  growth_areas jsonb,
  recommendations jsonb,
  development_path jsonb,
  responses jsonb,
  user_context jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.holistic_assessments enable row level security;
create index on public.holistic_assessments (user_id, created_at desc);
create policy "milik sendiri" on public.holistic_assessments for all to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create table public.character_assessments (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  overall_score numeric,
  integrity_score numeric,
  courage_score numeric,
  fairness_score numeric,
  responsibility_score numeric,
  humility_score numeric,
  compassion_score numeric,
  self_discipline_score numeric,
  ethical_decision_score numeric,
  risk_level text,
  percentile_rank numeric,
  validity_index numeric,
  recommendations jsonb,
  assessment_id uuid generated always as (id) stored unique,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.character_assessments enable row level security;
create index on public.character_assessments (user_id, created_at desc);
create policy "milik sendiri" on public.character_assessments for all to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create table public.cognitive_assessments (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  total_duration_seconds int,
  critical_thinking_score numeric,
  growth_mindset_score numeric,
  creative_efficacy_score numeric,
  metacognition_score numeric,
  cognitive_index numeric,
  overall_percentile numeric,
  development_level text,
  profile_pattern text,
  profile_title text,
  validity_flag boolean,
  straight_lining boolean,
  extreme_response_style boolean,
  completion_rate numeric,
  assessment_version text,
  assessment_id uuid generated always as (id) stored unique,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.cognitive_assessments enable row level security;
create index on public.cognitive_assessments (user_id, created_at desc);
create policy "milik sendiri" on public.cognitive_assessments for all to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create table public.emotional_intelligence_assessments (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  raw_score numeric,
  theta_score numeric,
  percentile numeric,
  intelligence_level text,
  subdomains jsonb,
  recommendations jsonb,
  properties jsonb,
  assessment_id uuid generated always as (id) stored unique,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.emotional_intelligence_assessments enable row level security;
create index on public.emotional_intelligence_assessments (user_id, created_at desc);
create policy "milik sendiri" on public.emotional_intelligence_assessments for all to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create table public.environmental_assessments (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  overall_score numeric,
  awareness_score numeric,
  sustainable_behavior_score numeric,
  work_life_balance_score numeric,
  digital_wellbeing_score numeric,
  minimalism_score numeric,
  energy_conservation_score numeric,
  community_engagement_score numeric,
  advocacy_score numeric,
  faculty_mean_comparison numeric,
  percentile_rank numeric,
  analysis_json jsonb,
  assessment_id uuid generated always as (id) stored unique,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.environmental_assessments enable row level security;
create index on public.environmental_assessments (user_id, created_at desc);
create policy "milik sendiri" on public.environmental_assessments for all to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create table public.financial_assessments (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  composite_score numeric,
  composite_percentile numeric,
  intelligence_level text,
  knowledge_score numeric,
  knowledge_percentile numeric,
  knowledge_theta numeric,
  behavior_score numeric,
  behavior_percentile numeric,
  attitude_score numeric,
  attitude_percentile numeric,
  subdomain_scores jsonb,
  recommendations jsonb,
  properties jsonb,
  assessment_id uuid generated always as (id) stored unique,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.financial_assessments enable row level security;
create index on public.financial_assessments (user_id, created_at desc);
create policy "milik sendiri" on public.financial_assessments for all to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create table public.health_assessments (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  physical_activity_score numeric,
  sleep_quality_score numeric,
  nutrition_score numeric,
  vitality_score numeric,
  preventive_score numeric,
  composite_score numeric,
  health_category text,
  risk_factors jsonb,
  assessment_id uuid generated always as (id) stored unique,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.health_assessments enable row level security;
create index on public.health_assessments (user_id, created_at desc);
create policy "milik sendiri" on public.health_assessments for all to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create table public.mental_health_assessments (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  emotional_score numeric,
  resilience_score numeric,
  stress_score numeric,
  social_support_score numeric,
  total_score numeric,
  raw_score numeric,
  normalized_score numeric,
  percentile numeric,
  risk_level text,
  validity_index numeric,
  validity_score numeric,
  validity_flags jsonb,
  subscales jsonb,
  red_flags jsonb,
  recommendations jsonb,
  interpretation jsonb,
  responses jsonb,
  assessment_id uuid generated always as (id) stored unique,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.mental_health_assessments enable row level security;
create index on public.mental_health_assessments (user_id, created_at desc);
create policy "milik sendiri" on public.mental_health_assessments for all to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create table public.mental_health_risk_tracking (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  last_assessment_id uuid references public.mental_health_assessments(id) on delete set null,
  current_risk_level text,
  risk_factors jsonb,
  status text default 'active',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.mental_health_risk_tracking enable row level security;
create index on public.mental_health_risk_tracking (user_id, created_at desc);
create index on public.mental_health_risk_tracking (last_assessment_id);
create policy "milik sendiri" on public.mental_health_risk_tracking for all to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create table public.physical_health_assessments (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  composite_score numeric,
  total_score numeric,
  overall_percentile numeric,
  percentile numeric,
  health_category text,
  physical_activity_score numeric,
  sleep_quality_score numeric,
  nutrition_score numeric,
  vitality_score numeric,
  preventive_health_score numeric,
  risk_factors jsonb,
  recommendations jsonb,
  details jsonb,
  validity_index numeric,
  response_time_seconds int,
  assessment_id uuid generated always as (id) stored unique,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.physical_health_assessments enable row level security;
create index on public.physical_health_assessments (user_id, created_at desc);
create policy "milik sendiri" on public.physical_health_assessments for all to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create table public.self_management_assessments (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  planning_score numeric,
  procrastination_score numeric,
  focus_score numeric,
  energy_score numeric,
  productivity_index numeric,
  overall_percentile numeric,
  development_level text,
  profile_pattern text,
  profile_title text,
  assessment_id uuid generated always as (id) stored unique,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.self_management_assessments enable row level security;
create index on public.self_management_assessments (user_id, created_at desc);
create policy "milik sendiri" on public.self_management_assessments for all to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create table public.social_assessments (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  awareness_score numeric,
  regulation_score numeric,
  empathy_score numeric,
  social_skills_score numeric,
  composite_score numeric,
  profile_type text,
  leadership_potential text,
  assessment_id uuid generated always as (id) stored unique,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.social_assessments enable row level security;
create index on public.social_assessments (user_id, created_at desc);
create policy "milik sendiri" on public.social_assessments for all to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create table public.spiritual_assessments (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  raw_score numeric,
  normalized_score numeric,
  t_score numeric,
  percentile_rank numeric,
  purpose_meaning_score numeric,
  gratitude_mindfulness_score numeric,
  connectedness_transcendence_score numeric,
  altruism_contribution_score numeric,
  balance_index numeric,
  developmental_stage text,
  analysis_json jsonb,
  assessment_id uuid generated always as (id) stored unique,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.spiritual_assessments enable row level security;
create index on public.spiritual_assessments (user_id, created_at desc);
create policy "milik sendiri" on public.spiritual_assessments for all to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create table public.idps (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  vision_statement text,
  status text default 'active',
  timeframe text,
  goals jsonb,
  resources jsonb,
  timeline jsonb,
  progress jsonb,
  current_participants int,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.idps enable row level security;
create index on public.idps (user_id, created_at desc);
create policy "milik sendiri" on public.idps for all to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create table public.development_roadmaps (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  session_id uuid references public.assessment_sessions(id) on delete cascade,
  status text default 'active',
  title text,
  phases jsonb default '[]',
  progress numeric default 0,
  last_updated timestamptz default now(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.development_roadmaps enable row level security;
create index on public.development_roadmaps (user_id, created_at desc);
create index on public.development_roadmaps (session_id);
create policy "milik sendiri" on public.development_roadmaps for all to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create table public.gap_analysis_results (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  session_id uuid references public.assessment_sessions(id) on delete cascade,
  dimension text not null,
  current_score int default 0,
  ideal_score int default 100,
  gap_score int generated always as (ideal_score-current_score) stored,
  priority_level text generated always as (case when ideal_score-current_score>60 then 'critical' when ideal_score-current_score>40 then 'high' when ideal_score-current_score>20 then 'moderate' else 'minimal' end) stored,
  recommendations jsonb default '[]',
  unique(session_id,dimension),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.gap_analysis_results enable row level security;
create index on public.gap_analysis_results (user_id, created_at desc);
create index on public.gap_analysis_results (session_id);
create policy "milik sendiri" on public.gap_analysis_results for all to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create table public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  title text,
  message text,
  type text,
  link text,
  read boolean default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.notifications enable row level security;
create index on public.notifications (user_id, created_at desc);
create policy "milik sendiri" on public.notifications for all to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create table public.registration_state (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null unique references auth.users(id) on delete cascade,
  current_layer int default 1,
  layer1_data jsonb,
  layer2_data jsonb,
  layer3_data jsonb,
  layer4_data jsonb,
  layer1_completed boolean default false,
  layer2_completed boolean default false,
  layer3_completed boolean default false,
  layer4_completed boolean default false,
  completed_at timestamptz,
  last_activity timestamptz default now(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.registration_state enable row level security;
create policy "milik sendiri" on public.registration_state for all to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create table public.xp_history (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  amount int,
  source text,
  description text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.xp_history enable row level security;
create index on public.xp_history (user_id, created_at desc);
create policy "milik sendiri" on public.xp_history for all to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create table public.content_generation_jobs (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  book_title text,
  book_url text,
  language text,
  description text,
  status text default 'pending',
  current_layer int default 0,
  total_layers int default 10,
  progress numeric default 0,
  started_at timestamptz,
  completed_at timestamptz,
  result jsonb,
  error text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.content_generation_jobs enable row level security;
create index on public.content_generation_jobs (user_id, created_at desc);
create policy "milik sendiri" on public.content_generation_jobs for all to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create table public.character_responses (
  id uuid primary key default gen_random_uuid(),
  assessment_id uuid not null references public.character_assessments(id) on delete cascade,
  question_id text,
  response_value numeric,
  response_time_ms int,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.character_responses enable row level security;
create index on public.character_responses (assessment_id);
create policy "milik sendiri" on public.character_responses for all to authenticated using (exists (select 1 from public.character_assessments p where p.id = assessment_id and p.user_id = (select auth.uid()))) with check (exists (select 1 from public.character_assessments p where p.id = assessment_id and p.user_id = (select auth.uid())));
create table public.cognitive_responses (
  id uuid primary key default gen_random_uuid(),
  assessment_id uuid not null references public.cognitive_assessments(id) on delete cascade,
  item_id text,
  response_value numeric,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.cognitive_responses enable row level security;
create index on public.cognitive_responses (assessment_id);
create policy "milik sendiri" on public.cognitive_responses for all to authenticated using (exists (select 1 from public.cognitive_assessments p where p.id = assessment_id and p.user_id = (select auth.uid()))) with check (exists (select 1 from public.cognitive_assessments p where p.id = assessment_id and p.user_id = (select auth.uid())));
create table public.cognitive_recommendations (
  id uuid primary key default gen_random_uuid(),
  assessment_id uuid not null references public.cognitive_assessments(id) on delete cascade,
  recommendation_type text,
  title text,
  description text,
  resources jsonb,
  priority_level text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.cognitive_recommendations enable row level security;
create index on public.cognitive_recommendations (assessment_id);
create policy "milik sendiri" on public.cognitive_recommendations for all to authenticated using (exists (select 1 from public.cognitive_assessments p where p.id = assessment_id and p.user_id = (select auth.uid()))) with check (exists (select 1 from public.cognitive_assessments p where p.id = assessment_id and p.user_id = (select auth.uid())));
create table public.emotional_responses (
  id uuid primary key default gen_random_uuid(),
  assessment_id uuid not null references public.emotional_intelligence_assessments(id) on delete cascade,
  question_id text,
  response_value text,
  response_score numeric,
  item_type text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.emotional_responses enable row level security;
create index on public.emotional_responses (assessment_id);
create policy "milik sendiri" on public.emotional_responses for all to authenticated using (exists (select 1 from public.emotional_intelligence_assessments p where p.id = assessment_id and p.user_id = (select auth.uid()))) with check (exists (select 1 from public.emotional_intelligence_assessments p where p.id = assessment_id and p.user_id = (select auth.uid())));
create table public.environmental_responses (
  id uuid primary key default gen_random_uuid(),
  assessment_id uuid not null references public.environmental_assessments(id) on delete cascade,
  question_id text,
  response_value numeric,
  response_time_ms int,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.environmental_responses enable row level security;
create index on public.environmental_responses (assessment_id);
create policy "milik sendiri" on public.environmental_responses for all to authenticated using (exists (select 1 from public.environmental_assessments p where p.id = assessment_id and p.user_id = (select auth.uid()))) with check (exists (select 1 from public.environmental_assessments p where p.id = assessment_id and p.user_id = (select auth.uid())));
create table public.financial_attitude_responses (
  id uuid primary key default gen_random_uuid(),
  assessment_id uuid not null references public.financial_assessments(id) on delete cascade,
  question_id text,
  response_value numeric,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.financial_attitude_responses enable row level security;
create index on public.financial_attitude_responses (assessment_id);
create policy "milik sendiri" on public.financial_attitude_responses for all to authenticated using (exists (select 1 from public.financial_assessments p where p.id = assessment_id and p.user_id = (select auth.uid()))) with check (exists (select 1 from public.financial_assessments p where p.id = assessment_id and p.user_id = (select auth.uid())));
create table public.financial_behavior_responses (
  id uuid primary key default gen_random_uuid(),
  assessment_id uuid not null references public.financial_assessments(id) on delete cascade,
  question_id text,
  response_value numeric,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.financial_behavior_responses enable row level security;
create index on public.financial_behavior_responses (assessment_id);
create policy "milik sendiri" on public.financial_behavior_responses for all to authenticated using (exists (select 1 from public.financial_assessments p where p.id = assessment_id and p.user_id = (select auth.uid()))) with check (exists (select 1 from public.financial_assessments p where p.id = assessment_id and p.user_id = (select auth.uid())));
create table public.financial_knowledge_responses (
  id uuid primary key default gen_random_uuid(),
  assessment_id uuid not null references public.financial_assessments(id) on delete cascade,
  question_id text,
  response_value text,
  is_correct boolean,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.financial_knowledge_responses enable row level security;
create index on public.financial_knowledge_responses (assessment_id);
create policy "milik sendiri" on public.financial_knowledge_responses for all to authenticated using (exists (select 1 from public.financial_assessments p where p.id = assessment_id and p.user_id = (select auth.uid()))) with check (exists (select 1 from public.financial_assessments p where p.id = assessment_id and p.user_id = (select auth.uid())));
create table public.health_risk_flags (
  id uuid primary key default gen_random_uuid(),
  assessment_id uuid not null references public.physical_health_assessments(id) on delete cascade,
  risk_code text,
  severity text,
  flag_message text,
  recommendation text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.health_risk_flags enable row level security;
create index on public.health_risk_flags (assessment_id);
create policy "milik sendiri" on public.health_risk_flags for all to authenticated using (exists (select 1 from public.physical_health_assessments p where p.id = assessment_id and p.user_id = (select auth.uid()))) with check (exists (select 1 from public.physical_health_assessments p where p.id = assessment_id and p.user_id = (select auth.uid())));
create table public.physical_health_responses (
  id uuid primary key default gen_random_uuid(),
  assessment_id uuid not null references public.physical_health_assessments(id) on delete cascade,
  question_id text,
  response_value numeric,
  confidence_level int,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.physical_health_responses enable row level security;
create index on public.physical_health_responses (assessment_id);
create policy "milik sendiri" on public.physical_health_responses for all to authenticated using (exists (select 1 from public.physical_health_assessments p where p.id = assessment_id and p.user_id = (select auth.uid()))) with check (exists (select 1 from public.physical_health_assessments p where p.id = assessment_id and p.user_id = (select auth.uid())));
create table public.physical_health_subdomains (
  id uuid primary key default gen_random_uuid(),
  assessment_id uuid not null references public.physical_health_assessments(id) on delete cascade,
  subdomain_name text,
  subdomain_score numeric,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.physical_health_subdomains enable row level security;
create index on public.physical_health_subdomains (assessment_id);
create policy "milik sendiri" on public.physical_health_subdomains for all to authenticated using (exists (select 1 from public.physical_health_assessments p where p.id = assessment_id and p.user_id = (select auth.uid()))) with check (exists (select 1 from public.physical_health_assessments p where p.id = assessment_id and p.user_id = (select auth.uid())));
create table public.spiritual_responses (
  id uuid primary key default gen_random_uuid(),
  assessment_id uuid not null references public.spiritual_assessments(id) on delete cascade,
  question_id text,
  response_value numeric,
  response_time_ms int,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.spiritual_responses enable row level security;
create index on public.spiritual_responses (assessment_id);
create policy "milik sendiri" on public.spiritual_responses for all to authenticated using (exists (select 1 from public.spiritual_assessments p where p.id = assessment_id and p.user_id = (select auth.uid()))) with check (exists (select 1 from public.spiritual_assessments p where p.id = assessment_id and p.user_id = (select auth.uid())));
create table public.courses (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  slug text unique not null,
  description text,
  short_description text,
  cover_image text,
  category text,
  subcategory text,
  level text default 'all_levels',
  duration int,
  xp_reward int default 0,
  certificate_enabled boolean default true,
  passing_score int default 70,
  status text default 'draft',
  featured boolean default false,
  published_at timestamptz,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.courses enable row level security;
create index on public.courses (created_by);
create policy "semua boleh baca" on public.courses for select to anon, authenticated using (status = 'published' or (select private.is_admin()));
create policy "admin insert" on public.courses for insert to authenticated with check ((select private.is_admin()));
create policy "admin update" on public.courses for update to authenticated using ((select private.is_admin())) with check ((select private.is_admin()));
create policy "admin delete" on public.courses for delete to authenticated using ((select private.is_admin()));
create table public.course_prerequisites (
  id uuid primary key default gen_random_uuid(),
  course_id uuid references public.courses(id) on delete cascade,
  prerequisite_course_id uuid references public.courses(id) on delete cascade,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.course_prerequisites enable row level security;
create index on public.course_prerequisites (course_id);
create index on public.course_prerequisites (prerequisite_course_id);
create policy "semua boleh baca" on public.course_prerequisites for select to anon, authenticated using (true);
create policy "admin insert" on public.course_prerequisites for insert to authenticated with check ((select private.is_admin()));
create policy "admin update" on public.course_prerequisites for update to authenticated using ((select private.is_admin())) with check ((select private.is_admin()));
create policy "admin delete" on public.course_prerequisites for delete to authenticated using ((select private.is_admin()));
create table public.modules (
  id uuid primary key default gen_random_uuid(),
  course_id uuid references public.courses(id) on delete cascade,
  title text not null,
  topic text,
  description text,
  learning_objectives jsonb,
  key_concepts jsonb,
  summary text,
  assessment_items jsonb,
  source_book_ids uuid[],
  status text,
  ai_model_used text,
  generation_time_ms int,
  order_index int default 0,
  podcast_url text,
  video_url text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.modules enable row level security;
create index on public.modules (course_id);
create policy "semua boleh baca" on public.modules for select to anon, authenticated using (true);
create policy "admin insert" on public.modules for insert to authenticated with check ((select private.is_admin()));
create policy "admin update" on public.modules for update to authenticated using ((select private.is_admin())) with check ((select private.is_admin()));
create policy "admin delete" on public.modules for delete to authenticated using ((select private.is_admin()));
create table public.lessons (
  id uuid primary key default gen_random_uuid(),
  module_id uuid references public.modules(id) on delete cascade,
  title text not null,
  content text,
  type text,
  video_url text,
  duration int,
  order_index int default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.lessons enable row level security;
create index on public.lessons (module_id);
create policy "semua boleh baca" on public.lessons for select to anon, authenticated using (true);
create policy "admin insert" on public.lessons for insert to authenticated with check ((select private.is_admin()));
create policy "admin update" on public.lessons for update to authenticated using ((select private.is_admin())) with check ((select private.is_admin()));
create policy "admin delete" on public.lessons for delete to authenticated using ((select private.is_admin()));
create table public.books (
  id uuid primary key default gen_random_uuid(),
  title text unique,
  author text,
  description text,
  category text,
  cover_url text,
  file_url text,
  original_filename text,
  drive_file_id text,
  drive_url text,
  drive_folder_id text,
  processing_status text default 'pending',
  page_count int,
  confidence_score numeric,
  processed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.books enable row level security;
create policy "semua boleh baca" on public.books for select to anon, authenticated using (true);
create policy "admin insert" on public.books for insert to authenticated with check ((select private.is_admin()));
create policy "admin update" on public.books for update to authenticated using ((select private.is_admin())) with check ((select private.is_admin()));
create policy "admin delete" on public.books for delete to authenticated using ((select private.is_admin()));
create table public.ebooks (
  id uuid primary key default gen_random_uuid(),
  title text,
  author text,
  description text,
  file_name text,
  cover_url text,
  output_dir text,
  drive_folder_id text,
  drive_folder_url text,
  drive_upload_status text,
  drive_upload_progress int,
  drive_uploaded_at timestamptz,
  processing_status text,
  processing_progress int default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.ebooks enable row level security;
create policy "semua boleh baca" on public.ebooks for select to anon, authenticated using (true);
create policy "admin insert" on public.ebooks for insert to authenticated with check ((select private.is_admin()));
create policy "admin update" on public.ebooks for update to authenticated using ((select private.is_admin())) with check ((select private.is_admin()));
create policy "admin delete" on public.ebooks for delete to authenticated using ((select private.is_admin()));
create table public.learning_resources (
  id uuid primary key default gen_random_uuid(),
  title text,
  description text,
  author text,
  external_id text unique,
  drive_id text,
  file_url text,
  preview_url text,
  file_type text,
  file_size bigint,
  format text,
  source text,
  category text,
  status text default 'available',
  metadata jsonb,
  mind_map_data text,
  slide_dock jsonb,
  infographic_data jsonb,
  tabular_data jsonb,
  derived_content jsonb,
  ai_persona_prompt text,
  processing_status text,
  key_takeaways jsonb,
  target_audience text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.learning_resources enable row level security;
create policy "semua boleh baca" on public.learning_resources for select to anon, authenticated using (true);
create policy "admin insert" on public.learning_resources for insert to authenticated with check ((select private.is_admin()));
create policy "admin update" on public.learning_resources for update to authenticated using ((select private.is_admin())) with check ((select private.is_admin()));
create policy "admin delete" on public.learning_resources for delete to authenticated using ((select private.is_admin()));
create table public.free_resources (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  description text,
  url text,
  image_url text,
  resource_type text default 'article',
  language text default 'id',
  target_dimensions text[] default '{}',
  skills text[] default '{}',
  difficulty text,
  duration_minutes int,
  source text,
  rating numeric,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.free_resources enable row level security;
create policy "semua boleh baca" on public.free_resources for select to anon, authenticated using (true);
create policy "admin insert" on public.free_resources for insert to authenticated with check ((select private.is_admin()));
create policy "admin update" on public.free_resources for update to authenticated using ((select private.is_admin())) with check ((select private.is_admin()));
create policy "admin delete" on public.free_resources for delete to authenticated using ((select private.is_admin()));
create table public.gre_resources (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  description text,
  type text,
  url text unique,
  languages text[],
  difficulty text,
  estimated_time_minutes int,
  format_tags text[],
  cost_info jsonb,
  source_platform text,
  external_id text,
  is_active boolean default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.gre_resources enable row level security;
create policy "semua boleh baca" on public.gre_resources for select to anon, authenticated using (true);
create policy "admin insert" on public.gre_resources for insert to authenticated with check ((select private.is_admin()));
create policy "admin update" on public.gre_resources for update to authenticated using ((select private.is_admin())) with check ((select private.is_admin()));
create policy "admin delete" on public.gre_resources for delete to authenticated using ((select private.is_admin()));
create table public.gre_quality_scores (
  id uuid primary key default gen_random_uuid(),
  resource_id uuid unique references public.gre_resources(id) on delete cascade,
  pedagogical_score numeric,
  scientific_accuracy_score numeric,
  technical_quality_score numeric,
  production_quality_score numeric,
  accessibility_score numeric,
  recency_score numeric,
  credibility_score numeric,
  engagement_potential_score numeric,
  practical_application_score numeric,
  cultural_relevance_score numeric,
  scalability_score numeric,
  impact_score numeric,
  overall_score numeric,
  last_assessed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.gre_quality_scores enable row level security;
create policy "semua boleh baca" on public.gre_quality_scores for select to anon, authenticated using (true);
create policy "admin insert" on public.gre_quality_scores for insert to authenticated with check ((select private.is_admin()));
create policy "admin update" on public.gre_quality_scores for update to authenticated using ((select private.is_admin())) with check ((select private.is_admin()));
create policy "admin delete" on public.gre_quality_scores for delete to authenticated using ((select private.is_admin()));
create table public.video_resources (
  id uuid primary key default gen_random_uuid(),
  topic_key text,
  course_id text,
  youtube_video_id text,
  title text,
  description text,
  thumbnail_url text,
  channel_title text,
  category text,
  unique(topic_key,youtube_video_id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.video_resources enable row level security;
create policy "semua boleh baca" on public.video_resources for select to anon, authenticated using (true);
create policy "admin insert" on public.video_resources for insert to authenticated with check ((select private.is_admin()));
create policy "admin update" on public.video_resources for update to authenticated using ((select private.is_admin())) with check ((select private.is_admin()));
create policy "admin delete" on public.video_resources for delete to authenticated using ((select private.is_admin()));
create table public.programs (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  description text,
  status text default 'active',
  start_date date,
  end_date date,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.programs enable row level security;
create policy "semua boleh baca" on public.programs for select to anon, authenticated using (true);
create policy "admin insert" on public.programs for insert to authenticated with check ((select private.is_admin()));
create policy "admin update" on public.programs for update to authenticated using ((select private.is_admin())) with check ((select private.is_admin()));
create policy "admin delete" on public.programs for delete to authenticated using ((select private.is_admin()));
create table public.achievements (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  description text,
  icon text,
  rarity text default 'common',
  xp_reward int default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.achievements enable row level security;
create policy "semua boleh baca" on public.achievements for select to anon, authenticated using (true);
create policy "admin insert" on public.achievements for insert to authenticated with check ((select private.is_admin()));
create policy "admin update" on public.achievements for update to authenticated using ((select private.is_admin())) with check ((select private.is_admin()));
create policy "admin delete" on public.achievements for delete to authenticated using ((select private.is_admin()));
create table public.quizzes (
  id uuid primary key default gen_random_uuid(),
  module_id uuid references public.modules(id) on delete cascade,
  title text,
  questions jsonb default '[]',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.quizzes enable row level security;
create index on public.quizzes (module_id);
create policy "semua boleh baca" on public.quizzes for select to anon, authenticated using (true);
create policy "admin insert" on public.quizzes for insert to authenticated with check ((select private.is_admin()));
create policy "admin update" on public.quizzes for update to authenticated using ((select private.is_admin())) with check ((select private.is_admin()));
create policy "admin delete" on public.quizzes for delete to authenticated using ((select private.is_admin()));
create table public.assessment_instruments (
  id uuid primary key default gen_random_uuid(),
  dimension text not null,
  subdimension text,
  question_text text not null,
  question_type text default 'scale',
  options jsonb,
  module_number int default 1,
  question_order int not null,
  estimated_seconds int default 20,
  weight numeric default 1,
  is_active boolean default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.assessment_instruments enable row level security;
create policy "semua boleh baca" on public.assessment_instruments for select to anon, authenticated using (true);
create policy "admin insert" on public.assessment_instruments for insert to authenticated with check ((select private.is_admin()));
create policy "admin update" on public.assessment_instruments for update to authenticated using ((select private.is_admin())) with check ((select private.is_admin()));
create policy "admin delete" on public.assessment_instruments for delete to authenticated using ((select private.is_admin()));
create table public.processed_books (
  id uuid primary key default gen_random_uuid(),
  title text,
  status text,
  file_name text,
  metadata jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.processed_books enable row level security;
create policy "admin saja" on public.processed_books for all to authenticated using ((select private.is_admin())) with check ((select private.is_admin()));
create table public.processing_jobs (
  id uuid primary key default gen_random_uuid(),
  job_id text unique,
  file_name text,
  file_id text,
  user_email text,
  status text,
  folder_link text,
  confidence_score numeric,
  evidence_level text,
  vr_suitability_score numeric,
  stepper_response jsonb,
  completed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.processing_jobs enable row level security;
create policy "admin saja" on public.processing_jobs for all to authenticated using ((select private.is_admin())) with check ((select private.is_admin()));
create table public.processing_logs (
  id uuid primary key default gen_random_uuid(),
  book_id uuid,
  module_id uuid,
  action text,
  status text,
  message text,
  details jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.processing_logs enable row level security;
create policy "admin saja" on public.processing_logs for all to authenticated using ((select private.is_admin())) with check ((select private.is_admin()));
create table public.ebook_processing_queue (
  id uuid primary key default gen_random_uuid(),
  ebook_id uuid references public.ebooks(id) on delete cascade,
  status text default 'pending',
  priority int default 1,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.ebook_processing_queue enable row level security;
create index on public.ebook_processing_queue (ebook_id);
create policy "admin saja" on public.ebook_processing_queue for all to authenticated using ((select private.is_admin())) with check ((select private.is_admin()));
create table public.ebook_upload_tracking (
  id uuid primary key default gen_random_uuid(),
  book_id uuid references public.ebooks(id) on delete cascade,
  status text,
  file_name text,
  error text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.ebook_upload_tracking enable row level security;
create index on public.ebook_upload_tracking (book_id);
create policy "admin saja" on public.ebook_upload_tracking for all to authenticated using ((select private.is_admin())) with check ((select private.is_admin()));

-- Tabel relasi ---------------------------------------------------------------
create table public.enrollments (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  course_id uuid not null references public.courses(id) on delete cascade,
  status text default 'active', progress numeric default 0,
  enrolled_at timestamptz default now(), started_at timestamptz, completed_at timestamptz,
  created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
  unique (user_id, course_id));
create table public.lesson_progress (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  course_id uuid references public.courses(id) on delete cascade,
  lesson_id uuid references public.lessons(id) on delete cascade,
  status text, progress numeric default 0, completed_at timestamptz,
  created_at timestamptz not null default now(), unique (user_id, lesson_id));
create table public.user_progress (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  module_id text not null, completed_at timestamptz, quiz_score numeric, xp_earned int,
  created_at timestamptz not null default now(), unique (user_id, module_id));
create table public.badges (
  id uuid primary key default gen_random_uuid(),
  user_id uuid references auth.users(id) on delete cascade, -- null = katalog umum
  name text not null, description text, icon_url text, rarity text default 'common',
  awarded_at timestamptz, created_at timestamptz not null default now());
create table public.user_badges (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  badge_id uuid not null references public.badges(id) on delete cascade,
  created_at timestamptz not null default now(), unique (user_id, badge_id));
create table public.user_achievements (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  achievement_id uuid not null references public.achievements(id) on delete cascade,
  viewed boolean default false, unlocked_at timestamptz default now(), unique (user_id, achievement_id));
create table public.resource_recommendations (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  resource_id uuid references public.free_resources(id) on delete cascade, gap_id uuid,
  is_bookmarked boolean default false, is_completed boolean default false, completed_at timestamptz,
  user_rating int, notes text,
  created_at timestamptz not null default now(), updated_at timestamptz not null default now());
create table public.assessment_responses (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  session_id uuid not null references public.assessment_sessions(id) on delete cascade,
  instrument_id uuid not null references public.assessment_instruments(id) on delete cascade,
  response int not null check (response between 1 and 10),
  created_at timestamptz not null default now(), unique (user_id, session_id, instrument_id));
create table public.comprehensive_responses (
  id uuid primary key default gen_random_uuid(),
  session_id uuid not null references public.assessment_sessions(id) on delete cascade,
  question_id uuid not null references public.assessment_instruments(id) on delete cascade,
  response_value int not null check (response_value between 1 and 10), response_time_seconds numeric, confidence_level int,
  created_at timestamptz not null default now(), unique (session_id, question_id));
create table public.beta_feedback (
  id uuid primary key default gen_random_uuid(),
  user_id uuid references auth.users(id) on delete set null,
  feedback_type text, content text, rating int, page_url text, category text,
  status text default 'new', priority text, user_agent text, admin_notes text,
  created_at timestamptz not null default now(), updated_at timestamptz not null default now());

do $$ declare t text; begin
  foreach t in array array['enrollments','lesson_progress','user_progress','user_badges','user_achievements','resource_recommendations','assessment_responses'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('create index on public.%I (user_id)', t);
    execute format('create policy "milik sendiri" on public.%I for all to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()))', t);
  end loop; end $$;
create index on public.enrollments (course_id);
create index on public.lesson_progress (course_id); create index on public.lesson_progress (lesson_id);
create index on public.user_badges (badge_id); create index on public.user_achievements (achievement_id);
create index on public.resource_recommendations (resource_id);
create index on public.assessment_responses (session_id); create index on public.assessment_responses (instrument_id);
create index on public.comprehensive_responses (question_id);
create index on public.badges (user_id); create index on public.beta_feedback (user_id);

alter table public.badges enable row level security;
create policy "katalog atau milik sendiri" on public.badges for select to authenticated using (user_id is null or user_id = (select auth.uid()));
create policy "tambah milik sendiri" on public.badges for insert to authenticated with check (user_id = (select auth.uid()));
alter table public.comprehensive_responses enable row level security;
create policy "milik sendiri" on public.comprehensive_responses for all to authenticated
  using (exists (select 1 from public.assessment_sessions s where s.id = session_id and s.user_id = (select auth.uid())))
  with check (exists (select 1 from public.assessment_sessions s where s.id = session_id and s.user_id = (select auth.uid())));
alter table public.beta_feedback enable row level security;
create policy "kirim feedback" on public.beta_feedback for insert to authenticated with check (user_id is null or user_id = (select auth.uid()));
create policy "baca feedback" on public.beta_feedback for select to authenticated using (user_id = (select auth.uid()) or (select private.is_admin()));
create policy "admin ubah feedback" on public.beta_feedback for update to authenticated using ((select private.is_admin())) with check ((select private.is_admin()));

create trigger on_auth_user_created after insert on auth.users for each row execute function private.handle_new_user();

-- Asesmen komprehensif -------------------------------------------------------
create function private.set_total_questions() returns trigger language plpgsql set search_path = '' as $$
begin select count(*) into new.total_questions from public.assessment_instruments where is_active; return new; end $$;
create trigger set_total_questions before insert on public.assessment_sessions for each row execute function private.set_total_questions();

create function public.calculate_comprehensive_gaps(p_session_id uuid) returns void language plpgsql security invoker set search_path = '' as $$
declare u uuid; s jsonb;
begin
  select user_id into u from public.assessment_sessions where id = p_session_id;
  if u is null then raise exception 'Sesi tidak ditemukan'; end if;
  insert into public.gap_analysis_results (user_id, session_id, dimension, current_score)
  select u, p_session_id, i.dimension, round(avg((r.response_value - 1) * 25.0))
  from public.comprehensive_responses r join public.assessment_instruments i on i.id = r.question_id
  where r.session_id = p_session_id group by i.dimension
  on conflict (session_id, dimension) do update set current_score = excluded.current_score;
  select jsonb_object_agg(dimension, current_score) into s from public.gap_analysis_results where session_id = p_session_id;
  update public.assessment_sessions set status = 'completed', completed_at = now(), dimension_scores = coalesce(s,'{}'), scores_snapshot = coalesce(s,'{}'),
    overall_score = coalesce((select round(avg(current_score)) from public.gap_analysis_results where session_id = p_session_id), 0)
  where id = p_session_id;
end $$;

create function public.generate_roadmap(p_session_id uuid) returns uuid language plpgsql security invoker set search_path = '' as $$
declare u uuid; r uuid;
begin
  select user_id into u from public.assessment_sessions where id = p_session_id;
  if u is null then raise exception 'Sesi tidak ditemukan'; end if;
  update public.development_roadmaps set status = 'archived' where user_id = u and status = 'active';
  insert into public.development_roadmaps (user_id, session_id, title, phases)
  select u, p_session_id, 'Roadmap Pengembangan', coalesce(jsonb_agg(jsonb_build_object('dimension', dimension, 'current_score', current_score,
    'gap_score', gap_score, 'priority_level', priority_level) order by gap_score desc), '[]')
  from public.gap_analysis_results where session_id = p_session_id returning id into r;
  return r;
end $$;

create function public.complete_assessment_session(p_session_id uuid) returns jsonb language plpgsql security invoker set search_path = '' as $$
begin
  insert into public.comprehensive_responses (session_id, question_id, response_value)
  select session_id, instrument_id, response from public.assessment_responses where session_id = p_session_id
  on conflict (session_id, question_id) do update set response_value = excluded.response_value;
  perform public.calculate_comprehensive_gaps(p_session_id);
  return (select dimension_scores from public.assessment_sessions where id = p_session_id);
end $$;

create function public.get_all_domain_scores(p_user_id uuid) returns table (domain text, score numeric) language sql stable security invoker set search_path = '' as $$
  select distinct on (dimension) dimension, current_score::numeric from public.gap_analysis_results where user_id = p_user_id order by dimension, created_at desc
$$;
create function public.calculate_domain_score(p_user_id uuid, p_domain text, p_days int default 30) returns numeric language sql stable security invoker set search_path = '' as $$
  select coalesce((select score from public.get_all_domain_scores(p_user_id) where domain = p_domain), 0)
$$;

revoke execute on all functions in schema public from public, anon;
grant execute on all functions in schema public to authenticated;

-- Hak akses Data API (RLS tetap berlaku)
grant usage on schema public to anon, authenticated, service_role;
grant select, insert, update, delete on all tables in schema public to authenticated, service_role;
grant select on all tables in schema public to anon;
revoke all on public.profiles, public.user_profiles, public.users, public.user_xp from anon;
revoke insert, delete on public.profiles, public.user_profiles, public.users, public.user_xp from authenticated;
revoke update on public.profiles from authenticated;
grant update (full_name, nrp, nim, department, faculty, study_program, semester, year_level, bio, phone, avatar_url,
  xp, total_xp, level, current_streak, streak_days, badges, updated_at) on public.profiles to authenticated;

-- 45 pertanyaan asesmen (5 per dimensi) ---------------------------------------
insert into public.assessment_instruments (dimension, question_text, module_number, question_order) values
('cognitive', 'Saya mampu menganalisis masalah kompleks menjadi bagian-bagian yang lebih kecil.', 1, 1),
('cognitive', 'Saya sering mencari solusi inovatif untuk tantangan yang saya hadapi.', 1, 2),
('cognitive', 'Saya mudah memahami konsep baru yang abstrak.', 1, 3),
('cognitive', 'Saya dapat mengevaluasi argumen secara objektif tanpa bias.', 1, 4),
('cognitive', 'Saya terus belajar hal baru di luar bidang studi utama saya.', 1, 5),
('self_management', 'Saya memiliki rutinitas harian yang produktif dan konsisten.', 2, 1),
('self_management', 'Saya menetapkan prioritas yang jelas setiap hari.', 2, 2),
('self_management', 'Saya jarang menunda pekerjaan penting hingga detik terakhir.', 2, 3),
('self_management', 'Saya memiliki tujuan jangka panjang yang spesifik dan terukur.', 2, 4),
('self_management', 'Saya mampu menyeimbangkan waktu antara kuliah, organisasi, dan istirahat.', 2, 5),
('financial', 'Saya mencatat setiap pemasukan dan pengeluaran bulanan saya.', 3, 1),
('financial', 'Saya memiliki rencana tabungan atau investasi rutin.', 3, 2),
('financial', 'Saya memahami perbedaan antara kebutuhan dan keinginan sebelum membeli sesuatu.', 3, 3),
('financial', 'Saya memiliki dana darurat untuk situasi tak terduga.', 3, 4),
('financial', 'Saya paham dasar-dasar instrumen investasi (saham, reksadana, dll).', 3, 5),
('physical', 'Saya tidur cukup (7-8 jam) setiap malam secara berkualitas.', 4, 1),
('physical', 'Saya rutin berolahraga minimal 3 kali seminggu.', 4, 2),
('physical', 'Saya memperhatikan nutrisi makanan yang saya konsumsi.', 4, 3),
('physical', 'Saya jarang merasa lelah berlebihan tanpa alasan jelas.', 4, 4),
('physical', 'Saya rutin melakukan pemeriksaan kesehatan berkala.', 4, 5),
('emotional', 'Saya sadar dan bisa menamai emosi yang saya rasakan saat itu terjadi.', 5, 1),
('emotional', 'Saya mampu tetap tenang di bawah tekanan tinggi.', 5, 2),
('emotional', 'Saya mudah berempati terhadap perasaan orang lain.', 5, 3),
('emotional', 'Saya bisa mengelola konflik dengan orang lain secara konstruktif.', 5, 4),
('emotional', 'Saya memiliki hubungan sosial yang mendukung dan positif.', 5, 5),
('mental', 'Saya merasa optimis tentang masa depan saya.', 6, 1),
('mental', 'Saya bisa bangkit kembali dengan cepat setelah mengalami kegagalan.', 6, 2),
('mental', 'Saya memiliki cara efektif untuk mengatasi stres.', 6, 3),
('mental', 'Saya merasa hidup saya bermakna dan memuaskan.', 6, 4),
('mental', 'Saya jarang merasa cemas berlebihan tentang hal-hal kecil.', 6, 5),
('character', 'Saya selalu bertindak jujur meskipun tidak ada yang melihat.', 7, 1),
('character', 'Saya memegang teguh janji yang telah saya buat.', 7, 2),
('character', 'Saya bertanggung jawab penuh atas kesalahan yang saya buat.', 7, 3),
('character', 'Saya menghargai perbedaan pendapat dan keberagaman.', 7, 4),
('character', 'Saya menjunjung tinggi etika akademik/profesional dalam setiap tindakan.', 7, 5),
('spiritual', 'Saya meluangkan waktu untuk refleksi diri atau ibadah setiap hari.', 8, 1),
('spiritual', 'Saya merasa terhubung dengan sesuatu yang lebih besar dari diri saya.', 8, 2),
('spiritual', 'Saya memiliki prinsip nilai yang membimbing keputusan hidup saya.', 8, 3),
('spiritual', 'Saya merasa damai dengan diri sendiri.', 8, 4),
('spiritual', 'Saya mempraktikkan rasa syukur secara rutin.', 8, 5),
('environmental', 'Saya aktif mengurangi penggunaan plastik sekali pakai.', 9, 1),
('environmental', 'Saya memilah sampah sesuai kategorinya.', 9, 2),
('environmental', 'Saya sadar akan dampak jejak karbon dari gaya hidup saya.', 9, 3),
('environmental', 'Saya berupaya menghemat energi (listrik/air) sehari-hari.', 9, 4),
('environmental', 'Saya mendukung inisiatif atau produk yang ramah lingkungan.', 9, 5);
