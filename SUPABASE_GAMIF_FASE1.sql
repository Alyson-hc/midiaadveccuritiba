-- =============================================================
-- GAMIFICAÇÃO — FASE 1: perfil estilo card + XP com histórico (ledger)
-- =============================================================
-- Rode 1x no SQL Editor do Supabase, DEPOIS dos SQLs anteriores.
-- 100% aditivo e re-executável (idempotente). Nada é apagado.
--
-- Reversão (se precisar): ao final do arquivo, bloco "REVERTER".
--
-- O que muda:
--  * volunteers ganha: avatar_url, avatar_preset, hobby, curiosity, skills, ranking_optout
--  * xp_ledger: TODO ponto vira uma linha (quem, quanto, motivo, origem, autor, data)
--  * gamif_config: valores de XP e curva de níveis editáveis pelo admin
--  * achievements: registro de conquistas (nível novo etc.), com data
--  * event_signups ganha attended_at/attended_by (líder confirma presença)
--  * Os triggers antigos (+50 ao confirmar, rating*20) são trocados por triggers
--    que gravam no ledger. O XP já existente vira a linha "inicial" do ledger.
--
-- Regras padrão (editáveis em gamif_config):
--  * presença confirmada pelo líder ........ +50 XP
--  * confirmar escala com antecedência ..... +10 XP (>= 1 dia antes)
--  * concluir treinamento (etapa 4) ........ +100 XP
--  * feedback do líder ..................... nota x 20 XP (como já era)
--
-- LIMITE HONESTO: o app não usa Supabase Auth (RLS é aberto, como no resto do
-- sistema). Então "voluntário não pontua a si mesmo" é garantido pela interface
-- e pelos triggers (pontos de escala só entram quando attended_at é marcado;
-- o ledger não aceita UPDATE/DELETE), mas quem tem a chave anon e conhece a API
-- poderia inserir linhas. Para blindar de verdade, o próximo passo é migrar
-- para Supabase Auth + policies por papel.
-- =============================================================

create extension if not exists "pgcrypto";

-- 1) PERFIL --------------------------------------------------
alter table public.volunteers add column if not exists avatar_url     text;
alter table public.volunteers add column if not exists avatar_preset  text;
alter table public.volunteers add column if not exists hobby          text;
alter table public.volunteers add column if not exists curiosity      text;
alter table public.volunteers add column if not exists skills         jsonb   not null default '[]'::jsonb;
alter table public.volunteers add column if not exists ranking_optout boolean not null default false;

-- 2) CONFIG --------------------------------------------------
create table if not exists public.gamif_config (
  id          int primary key default 1 check (id = 1),
  xp_rules    jsonb not null default '{"escala_presenca":50,"escala_antecedencia":10,"treinamento":100,"feedback_por_estrela":20}'::jsonb,
  level_base  int   not null default 50 check (level_base > 0),
  updated_at  timestamptz not null default now(),
  updated_by  text
);
insert into public.gamif_config (id) values (1) on conflict (id) do nothing;

-- nível = 1 + floor(sqrt(xp / base))   (mesma curva que o app já usava, base 50)
create or replace function public.gamif_level(p_xp int)
returns int language sql stable as $$
  select 1 + floor(sqrt(greatest(coalesce(p_xp, 0), 0)::numeric /
         coalesce((select level_base from public.gamif_config where id = 1), 50)))::int;
$$;

create or replace function public.gamif_rule(p_key text, p_default int)
returns int language sql stable as $$
  select coalesce((select (xp_rules ->> p_key)::int from public.gamif_config where id = 1), p_default);
$$;

-- 3) LEDGER --------------------------------------------------
create table if not exists public.xp_ledger (
  id            uuid primary key default gen_random_uuid(),
  volunteer_id  uuid not null references public.volunteers(id) on delete cascade,
  points        int  not null check (points <> 0),
  reason        text not null,
  -- origem: inicial | escala | antecedencia | treinamento | feedback | reconhecimento | ajuste | estorno
  source        text not null,
  signup_id     uuid,   -- sem FK de propósito: apagar a escala não pode mexer no histórico
  reverses_id   uuid references public.xp_ledger(id),
  created_by    text,
  created_at    timestamptz not null default now(),
  constraint xp_ledger_ajuste_precisa_autor
    check (source not in ('ajuste','reconhecimento','estorno') or coalesce(created_by, '') <> '')
);
create index if not exists idx_xp_ledger_vol  on public.xp_ledger(volunteer_id, created_at desc);
create index if not exists idx_xp_ledger_src  on public.xp_ledger(source);
-- um estorno por lançamento
create unique index if not exists uq_xp_ledger_reverses on public.xp_ledger(reverses_id) where reverses_id is not null;
-- escala/antecedência: no máximo 1 por inscrição (idempotente)
create unique index if not exists uq_xp_ledger_signup on public.xp_ledger(signup_id, source) where signup_id is not null and reverses_id is null;
-- treinamento concluído: 1 vez por pessoa
create unique index if not exists uq_xp_ledger_treino on public.xp_ledger(volunteer_id) where source = 'treinamento';

-- ledger é só-insert: histórico auditável
create or replace function public.xp_ledger_immutable()
returns trigger language plpgsql as $$
begin
  raise exception 'xp_ledger é imutável: para corrigir, lance um estorno.';
end; $$;
drop trigger if exists trg_xp_ledger_no_update on public.xp_ledger;
create trigger trg_xp_ledger_no_update before update on public.xp_ledger
for each row execute function public.xp_ledger_immutable();
-- (delete só via cascade quando o voluntário é removido: o cascade passa por aqui,
--  então o trigger de delete só bloqueia delete direto)
create or replace function public.xp_ledger_no_direct_delete()
returns trigger language plpgsql as $$
begin
  if pg_trigger_depth() > 1 then return old; end if;  -- cascade de voluntário removido
  raise exception 'xp_ledger é imutável: para corrigir, lance um estorno.';
end; $$;
drop trigger if exists trg_xp_ledger_no_delete on public.xp_ledger;
create trigger trg_xp_ledger_no_delete before delete on public.xp_ledger
for each row execute function public.xp_ledger_no_direct_delete();

alter table public.xp_ledger enable row level security;
drop policy if exists xp_ledger_select on public.xp_ledger;
drop policy if exists xp_ledger_insert on public.xp_ledger;
create policy xp_ledger_select on public.xp_ledger for select using (true);
create policy xp_ledger_insert on public.xp_ledger for insert with check (true);
-- sem policy de update/delete: bloqueado também por RLS

-- 4) CONQUISTAS ---------------------------------------------
create table if not exists public.achievements (
  id            uuid primary key default gen_random_uuid(),
  volunteer_id  uuid not null references public.volunteers(id) on delete cascade,
  code          text not null,          -- ex.: nivel_5, primeira_escala
  title         text not null,
  earned_at     timestamptz not null default now(),
  unique (volunteer_id, code)
);
create index if not exists idx_achievements_vol on public.achievements(volunteer_id);
alter table public.achievements enable row level security;
drop policy if exists achievements_all on public.achievements;
create policy achievements_all on public.achievements for all using (true) with check (true);

-- 5) PRESENÇA ------------------------------------------------
alter table public.event_signups add column if not exists attended_at timestamptz;
alter table public.event_signups add column if not exists attended_by text;

-- 6) TRIGGERS DE XP -----------------------------------------
-- 6a) ledger -> volunteers.xp/level (+ conquista de nível)
create or replace function public.xp_ledger_apply()
returns trigger language plpgsql security definer set search_path = public as $$
declare v_old int; v_new int; v_lvl_old int; v_lvl_new int;
begin
  if new.source = 'inicial' then return new; end if;  -- xp já estava no cadastro
  select xp, level into v_old, v_lvl_old from public.volunteers where id = new.volunteer_id for update;
  if not found then return new; end if;
  v_new := greatest(0, coalesce(v_old, 0) + new.points);
  v_lvl_new := public.gamif_level(v_new);
  update public.volunteers set xp = v_new, level = v_lvl_new where id = new.volunteer_id;
  if v_lvl_new > coalesce(v_lvl_old, 1) then
    insert into public.achievements (volunteer_id, code, title)
    select new.volunteer_id, 'nivel_' || n, 'Chegou ao nível ' || n
    from generate_series(coalesce(v_lvl_old, 1) + 1, v_lvl_new) n
    on conflict (volunteer_id, code) do nothing;
  end if;
  return new;
end; $$;
drop trigger if exists trg_xp_ledger_apply on public.xp_ledger;
create trigger trg_xp_ledger_apply after insert on public.xp_ledger
for each row execute function public.xp_ledger_apply();

-- 6b) troca os triggers antigos (XP solto) pelos novos (ledger)
drop trigger if exists trg_signup_xp   on public.event_signups;
drop trigger if exists trg_feedback_xp on public.feedbacks;

-- confirmou a escala: +antecedência (só se faltava >= 1 dia pro evento)
-- marcou presença: +escala_presenca; desmarcou: estorna o lançamento
create or replace function public.gamif_signup_xp()
returns trigger language plpgsql security definer set search_path = public as $$
declare v_date date; v_orig public.xp_ledger%rowtype;
begin
  select event_date into v_date from public.events where id = new.event_id;

  if tg_op = 'UPDATE' and new.status = 'confirmado' and old.status is distinct from 'confirmado'
     and v_date is not null and v_date - current_date >= 1 then
    insert into public.xp_ledger (volunteer_id, points, reason, source, signup_id, created_by)
    values (new.volunteer_id, public.gamif_rule('escala_antecedencia', 10),
            'Confirmou a escala com antecedência', 'antecedencia', new.id, 'sistema')
    on conflict do nothing;
  end if;

  if tg_op = 'UPDATE' and new.attended_at is not null and old.attended_at is null then
    insert into public.xp_ledger (volunteer_id, points, reason, source, signup_id, created_by)
    values (new.volunteer_id, public.gamif_rule('escala_presenca', 50),
            'Serviu na escala (presença confirmada)', 'escala', new.id, coalesce(new.attended_by, 'líder'))
    on conflict do nothing;
  end if;

  if tg_op = 'UPDATE' and new.attended_at is null and old.attended_at is not null then
    select * into v_orig from public.xp_ledger
      where signup_id = new.id and source = 'escala' and reverses_id is null
        and not exists (select 1 from public.xp_ledger r where r.reverses_id = xp_ledger.id)
      limit 1;
    if found then
      insert into public.xp_ledger (volunteer_id, points, reason, source, signup_id, reverses_id, created_by)
      values (v_orig.volunteer_id, -v_orig.points, 'Estorno: presença desmarcada', 'estorno', null, v_orig.id,
              coalesce(old.attended_by, 'líder'));
    end if;
  end if;
  return new;
end; $$;
drop trigger if exists trg_gamif_signup_xp on public.event_signups;
create trigger trg_gamif_signup_xp after update on public.event_signups
for each row execute function public.gamif_signup_xp();

-- feedback: nota x 20 (como já era), agora no ledger
create or replace function public.gamif_feedback_xp()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.xp_ledger (volunteer_id, points, reason, source, created_by)
  values (new.volunteer_id, new.rating * public.gamif_rule('feedback_por_estrela', 20),
          'Retorno do líder (' || new.rating || ' estrelas)', 'feedback', coalesce(new.author, 'líder'));
  return new;
end; $$;
drop trigger if exists trg_gamif_feedback_xp on public.feedbacks;
create trigger trg_gamif_feedback_xp after insert on public.feedbacks
for each row execute function public.gamif_feedback_xp();

-- treinamento concluído (etapa 4): +100 uma vez
create or replace function public.gamif_training_xp()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.training_stage = 4 and coalesce(old.training_stage, 0) < 4 then
    insert into public.xp_ledger (volunteer_id, points, reason, source, created_by)
    values (new.id, public.gamif_rule('treinamento', 100), 'Concluiu o treinamento', 'treinamento', 'sistema')
    on conflict do nothing;
  end if;
  return new;
end; $$;
drop trigger if exists trg_gamif_training_xp on public.volunteers;
create trigger trg_gamif_training_xp after update of training_stage on public.volunteers
for each row execute function public.gamif_training_xp();

-- 7) BACKFILL: XP que já existe vira a linha "inicial" (não soma de novo)
insert into public.xp_ledger (volunteer_id, points, reason, source, created_by)
select v.id, v.xp, 'XP acumulado antes do histórico', 'inicial', 'sistema'
from public.volunteers v
where coalesce(v.xp, 0) > 0
  and not exists (select 1 from public.xp_ledger l where l.volunteer_id = v.id);

-- 8) REALTIME ------------------------------------------------
do $$ begin alter publication supabase_realtime add table public.xp_ledger;
exception when duplicate_object then null; end $$;
do $$ begin alter publication supabase_realtime add table public.achievements;
exception when duplicate_object then null; end $$;
do $$ begin alter publication supabase_realtime add table public.gamif_config;
exception when duplicate_object then null; end $$;

alter table public.gamif_config enable row level security;
drop policy if exists gamif_config_all on public.gamif_config;
create policy gamif_config_all on public.gamif_config for all using (true) with check (true);

notify pgrst, 'reload schema';

-- =============================================================
-- REVERTER (só se precisar; NÃO apaga dados de voluntários):
--   drop trigger if exists trg_gamif_signup_xp   on public.event_signups;
--   drop trigger if exists trg_gamif_feedback_xp on public.feedbacks;
--   drop trigger if exists trg_gamif_training_xp on public.volunteers;
--   drop trigger if exists trg_xp_ledger_apply   on public.xp_ledger;
--   -- e recriar os antigos, de SUPABASE_FEEDBACKS.sql (feedback_award_xp / signup_award_xp)
--   -- as tabelas novas podem ficar; o app antigo ignora.
-- =============================================================
