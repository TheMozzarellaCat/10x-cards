-- =====================================================================
-- Migration: Create Core Schema for 10xCards
-- =====================================================================
-- Purpose: Initialize the core database schema including flashcards,
--          generations, and generation_error_logs tables with proper
--          relationships, indexes, triggers, and RLS policies.
--
-- Tables Created:
--   - generations: Tracks AI generation sessions and metrics
--   - flashcards: Stores user flashcards with source tracking
--   - generation_error_logs: Logs errors during generation process
--
-- Dependencies:
--   - Requires auth.users table (managed by Supabase Auth)
--
-- Security:
--   - RLS enabled on all tables
--   - User-scoped policies (auth.uid() = user_id)
-- =====================================================================

-- =====================================================================
-- Table: generations
-- =====================================================================
-- Stores metadata about each flashcard generation session including
-- AI model used, counts of generated/accepted cards, and performance metrics.
-- =====================================================================

create table public.generations (
  id bigserial primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  model varchar not null,
  generated_count integer not null,
  accepted_unedited_count integer,
  accepted_edited_count integer,
  source_text_hash varchar not null,
  source_text_length integer not null check (source_text_length between 1000 and 10000),
  generation_duration integer not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- Index for efficient user-specific queries
create index idx_generations_user_id on public.generations(user_id);

-- Add comment explaining the table purpose
comment on table public.generations is 'Tracks AI generation sessions with metrics and source text information';
comment on column public.generations.source_text_hash is 'Hash of source text to prevent duplicate processing';
comment on column public.generations.source_text_length is 'Character count of source text (1000-10000)';
comment on column public.generations.generation_duration is 'Duration of generation in milliseconds';

-- =====================================================================
-- Table: flashcards
-- =====================================================================
-- Stores individual flashcards created by users, either manually,
-- via AI generation, or edited from AI suggestions.
-- =====================================================================

create table public.flashcards (
  id bigserial primary key,
  front varchar(200) not null,
  back varchar(500) not null,
  source varchar not null check (source in ('ai-full', 'ai-edited', 'manual')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  generation_id bigint references public.generations(id) on delete set null,
  user_id uuid not null references auth.users(id) on delete cascade
);

-- Indexes for efficient queries
create index idx_flashcards_user_id on public.flashcards(user_id);
create index idx_flashcards_generation_id on public.flashcards(generation_id);

-- Add comments explaining key columns
comment on table public.flashcards is 'User flashcards with source tracking and AI generation linkage';
comment on column public.flashcards.source is 'Origin of flashcard: ai-full (unedited AI), ai-edited (user modified AI), or manual';
comment on column public.flashcards.generation_id is 'Links to generation session, nullable for manual cards';

-- =====================================================================
-- Table: generation_error_logs
-- =====================================================================
-- Logs errors that occur during the AI generation process for
-- debugging and monitoring purposes.
-- =====================================================================

create table public.generation_error_logs (
  id bigserial primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  model varchar not null,
  source_text_hash varchar not null,
  source_text_length integer not null check (source_text_length between 1000 and 10000),
  error_code varchar(100) not null,
  error_message text not null,
  created_at timestamptz not null default now()
);

-- Index for efficient user-specific error lookups
create index idx_generation_error_logs_user_id on public.generation_error_logs(user_id);

-- Add comments
comment on table public.generation_error_logs is 'Logs errors during flashcard generation for monitoring and debugging';
comment on column public.generation_error_logs.error_code is 'Machine-readable error code for categorization';

-- =====================================================================
-- Trigger: Auto-update updated_at on flashcards
-- =====================================================================
-- Automatically updates the updated_at timestamp whenever a flashcard
-- record is modified.
-- =====================================================================

create or replace function public.handle_updated_at()
returns trigger as $$
begin
  new.updated_at = now();
  return new;
end;
$$ language plpgsql;

-- Trigger for flashcards table
create trigger set_updated_at
  before update on public.flashcards
  for each row
  execute function public.handle_updated_at();

comment on function public.handle_updated_at() is 'Automatically updates updated_at timestamp on record modification';

-- =====================================================================
-- Enable Row Level Security (RLS)
-- =====================================================================
-- All tables require RLS to ensure users can only access their own data.
-- =====================================================================

alter table public.flashcards enable row level security;
alter table public.generations enable row level security;
alter table public.generation_error_logs enable row level security;

-- =====================================================================
-- RLS Policies: flashcards
-- =====================================================================
-- Users can only access their own flashcards. All operations (select,
-- insert, update, delete) are restricted to records where the user_id
-- matches the authenticated user's ID.
-- =====================================================================

-- Policy: Authenticated users can select their own flashcards
create policy "Users can view their own flashcards"
  on public.flashcards
  for select
  to authenticated
  using (auth.uid() = user_id);

-- Policy: Authenticated users can insert their own flashcards
create policy "Users can create their own flashcards"
  on public.flashcards
  for insert
  to authenticated
  with check (auth.uid() = user_id);

-- Policy: Authenticated users can update their own flashcards
create policy "Users can update their own flashcards"
  on public.flashcards
  for update
  to authenticated
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

-- Policy: Authenticated users can delete their own flashcards
create policy "Users can delete their own flashcards"
  on public.flashcards
  for delete
  to authenticated
  using (auth.uid() = user_id);

-- =====================================================================
-- RLS Policies: generations
-- =====================================================================
-- Users can only access their own generation records. All operations
-- are restricted to records where the user_id matches the authenticated
-- user's ID.
-- =====================================================================

-- Policy: Authenticated users can select their own generations
create policy "Users can view their own generations"
  on public.generations
  for select
  to authenticated
  using (auth.uid() = user_id);

-- Policy: Authenticated users can insert their own generations
create policy "Users can create their own generations"
  on public.generations
  for insert
  to authenticated
  with check (auth.uid() = user_id);

-- Policy: Authenticated users can update their own generations
create policy "Users can update their own generations"
  on public.generations
  for update
  to authenticated
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

-- Policy: Authenticated users can delete their own generations
create policy "Users can delete their own generations"
  on public.generations
  for delete
  to authenticated
  using (auth.uid() = user_id);

-- =====================================================================
-- RLS Policies: generation_error_logs
-- =====================================================================
-- Users can only access their own error logs. All operations are
-- restricted to records where the user_id matches the authenticated
-- user's ID.
-- =====================================================================

-- Policy: Authenticated users can select their own error logs
create policy "Users can view their own error logs"
  on public.generation_error_logs
  for select
  to authenticated
  using (auth.uid() = user_id);

-- Policy: Authenticated users can insert their own error logs
create policy "Users can create their own error logs"
  on public.generation_error_logs
  for insert
  to authenticated
  with check (auth.uid() = user_id);

-- Policy: Authenticated users can update their own error logs
create policy "Users can update their own error logs"
  on public.generation_error_logs
  for update
  to authenticated
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

-- Policy: Authenticated users can delete their own error logs
create policy "Users can delete their own error logs"
  on public.generation_error_logs
  for delete
  to authenticated
  using (auth.uid() = user_id);

-- =====================================================================
-- End of Migration
-- =====================================================================

