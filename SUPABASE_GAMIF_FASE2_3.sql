-- =============================================================
-- GAMIFICAÇÃO — FASES 2 e 3: conquistas, reconhecimento, brindes,
-- confirmação/check-in/troca de escala, avisos
-- =============================================================
-- Rode 1x no SQL Editor do Supabase, DEPOIS de SUPABASE_GAMIF_FASE1.sql.
-- Aditivo e re-executável. Nada é apagado.
--
-- Muda uma regra da Fase 1: o bônus de ANTECEDÊNCIA (+10) agora vem do toque
-- "Vou estar lá" do próprio voluntário (volunteer_confirmed_at), feito 1+ dia
-- antes do evento — e não mais do líder mudar o status da escala.
-- =============================================================

create extension if not exists "pgcrypto";

-- 1) CONFIG: avisos por WhatsApp (desligado por padrão) ------
alter table public.gamif_config add column if not exists notify_gamif boolean not null default false;

-- 2) ESCALA: confirmação do voluntário e check-in no dia -----
alter table public.event_signups add column if not exists volunteer_confirmed_at timestamptz;
alter table public.event_signups add column if not exists checked_in_at          timestamptz;

-- 3) RECONHECIMENTO (kudos) ----------------------------------
create table if not exists public.recognitions (
  id            uuid primary key default gen_random_uuid(),
  volunteer_id  uuid not null references public.volunteers(id) on delete cascade,
  message       text not null check (length(trim(message)) > 0),
  bonus_xp      int  not null default 0 check (bonus_xp between 0 and 200),
  created_by    text not null,
  created_at    timestamptz not null default now()
);
create index if not exists idx_recognitions_vol  on public.recognitions(volunteer_id, created_at desc);
create index if not exists idx_recognitions_date on public.recognitions(created_at desc);

-- 4) BRINDES / PREMIAÇÕES ENTREGUES --------------------------
create table if not exists public.rewards (
  id            uuid primary key default gen_random_uuid(),
  volunteer_id  uuid not null references public.volunteers(id) on delete cascade,
  item          text not null check (length(trim(item)) > 0),
  note          text,
  delivered_by  text not null,
  delivered_at  timestamptz not null default now()
);
create index if not exists idx_rewards_vol on public.rewards(volunteer_id, delivered_at desc);

-- 5) PEDIDOS DE TROCA ----------------------------------------
create table if not exists public.swap_requests (
  id            uuid primary key default gen_random_uuid(),
  signup_id     uuid not null references public.event_signups(id) on delete cascade,
  volunteer_id  uuid not null references public.volunteers(id) on delete cascade,
  event_id      uuid not null references public.events(id) on delete cascade,
  reason        text,
  status        text not null default 'pendente',   -- pendente | resolvido | cancelado
  resolved_by   text,
  created_at    timestamptz not null default now(),
  resolved_at   timestamptz
);
create index if not exists idx_swap_status on public.swap_requests(status);
-- um pedido pendente por escala
create unique index if not exists uq_swap_pending on public.swap_requests(signup_id) where status = 'pendente';

-- RLS aberto (igual ao resto do sistema)
alter table public.recognitions  enable row level security;
alter table public.rewards       enable row level security;
alter table public.swap_requests enable row level security;
drop policy if exists recognitions_all  on public.recognitions;
drop policy if exists rewards_all       on public.rewards;
drop policy if exists swap_requests_all on public.swap_requests;
create policy recognitions_all  on public.recognitions  for all using (true) with check (true);
create policy rewards_all       on public.rewards       for all using (true) with check (true);
create policy swap_requests_all on public.swap_requests for all using (true) with check (true);

-- 6) CONQUISTAS AUTOMÁTICAS ----------------------------------
create or replace function public.gamif_grant(p_vol uuid, p_code text, p_title text)
returns void language sql security definer set search_path = public as $$
  insert into public.achievements (volunteer_id, code, title) values (p_vol, p_code, p_title)
  on conflict (volunteer_id, code) do nothing;
$$;

create or replace function public.gamif_check_achievements(p_vol uuid)
returns void language plpgsql security definer set search_path = public as $$
declare v_served int; v_checkins int; v_streak int;
begin
  select count(*) into v_served from public.event_signups where volunteer_id = p_vol and attended_at is not null;
  if v_served >= 1  then perform public.gamif_grant(p_vol, 'primeira_escala', 'Primeira escala servida'); end if;
  if v_served >= 5  then perform public.gamif_grant(p_vol, 'escalas_5',  '5 escalas servidas');  end if;
  if v_served >= 10 then perform public.gamif_grant(p_vol, 'escalas_10', '10 escalas servidas'); end if;
  if v_served >= 25 then perform public.gamif_grant(p_vol, 'escalas_25', '25 escalas servidas'); end if;

  select count(*) into v_checkins from public.event_signups
    where volunteer_id = p_vol and attended_at is not null and checked_in_at is not null;
  if v_checkins >= 5 then perform public.gamif_grant(p_vol, 'checkin_5', 'Sempre presente: 5 check-ins no dia'); end if;

  -- sequência de semanas seguidas servindo (ilhas de semanas consecutivas)
  select coalesce(max(c), 0) into v_streak from (
    select count(*) c from (
      select wk - row_number() over (order by wk) g from (
        select distinct (extract(epoch from date_trunc('week', e.event_date::timestamp)) / 604800)::int wk
        from public.event_signups s join public.events e on e.id = s.event_id
        where s.volunteer_id = p_vol and s.attended_at is not null
      ) w
    ) x group by g
  ) y;
  if v_streak >= 4 then perform public.gamif_grant(p_vol, 'sequencia_4', '4 semanas seguidas servindo'); end if;
end; $$;

-- 7) TRIGGER DA ESCALA (substitui o da Fase 1) ---------------
create or replace function public.gamif_signup_xp()
returns trigger language plpgsql security definer set search_path = public as $$
declare v_date date; v_orig public.xp_ledger%rowtype;
begin
  select event_date into v_date from public.events where id = new.event_id;

  -- "Vou estar lá" com 1+ dia de antecedência
  if tg_op = 'UPDATE' and new.volunteer_confirmed_at is not null and old.volunteer_confirmed_at is null
     and new.status <> 'recusado' and v_date is not null and v_date - current_date >= 1 then
    insert into public.xp_ledger (volunteer_id, points, reason, source, signup_id, created_by)
    values (new.volunteer_id, public.gamif_rule('escala_antecedencia', 10),
            'Confirmou a escala com antecedência', 'antecedencia', new.id, 'sistema')
    on conflict do nothing;
  end if;

  -- presença confirmada pelo líder
  if tg_op = 'UPDATE' and new.attended_at is not null and old.attended_at is null then
    insert into public.xp_ledger (volunteer_id, points, reason, source, signup_id, created_by)
    values (new.volunteer_id, public.gamif_rule('escala_presenca', 50),
            'Serviu na escala (presença confirmada)', 'escala', new.id, coalesce(new.attended_by, 'líder'))
    on conflict do nothing;
    perform public.gamif_check_achievements(new.volunteer_id);
  end if;

  -- presença desmarcada: estorna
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
-- (o trigger trg_gamif_signup_xp da Fase 1 já aponta para esta função)

-- 8) RECONHECIMENTO: bônus de XP + conquista ------------------
create or replace function public.gamif_recognition_apply()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.bonus_xp > 0 then
    insert into public.xp_ledger (volunteer_id, points, reason, source, created_by)
    values (new.volunteer_id, new.bonus_xp, 'Reconhecimento: ' || left(new.message, 80), 'reconhecimento', new.created_by);
  end if;
  perform public.gamif_grant(new.volunteer_id, 'reconhecido', 'Reconhecido pela liderança');
  return new;
end; $$;
drop trigger if exists trg_gamif_recognition on public.recognitions;
create trigger trg_gamif_recognition after insert on public.recognitions
for each row execute function public.gamif_recognition_apply();

-- 9) TREINAMENTO: também gera conquista -----------------------
create or replace function public.gamif_training_xp()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.training_stage = 4 and coalesce(old.training_stage, 0) < 4 then
    insert into public.xp_ledger (volunteer_id, points, reason, source, created_by)
    values (new.id, public.gamif_rule('treinamento', 100), 'Concluiu o treinamento', 'treinamento', 'sistema')
    on conflict do nothing;
    perform public.gamif_grant(new.id, 'treinamento', 'Formado no treinamento');
  end if;
  return new;
end; $$;

-- 10) BACKFILL: quem já serviu ganha as conquistas que merece --
do $$ declare r record; begin
  for r in select distinct volunteer_id from public.event_signups where attended_at is not null loop
    perform public.gamif_check_achievements(r.volunteer_id);
  end loop;
end $$;

-- 11) REALTIME -------------------------------------------------
do $$ begin alter publication supabase_realtime add table public.recognitions;
exception when duplicate_object then null; end $$;
do $$ begin alter publication supabase_realtime add table public.rewards;
exception when duplicate_object then null; end $$;
do $$ begin alter publication supabase_realtime add table public.swap_requests;
exception when duplicate_object then null; end $$;

notify pgrst, 'reload schema';
