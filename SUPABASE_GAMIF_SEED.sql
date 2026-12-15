-- =============================================================
-- DADOS DE EXEMPLO da gamificação (opcional) — rode DEPOIS do SUPABASE_GAMIF_FASE1.sql
-- Cria 8 voluntários de mentira (e-mail @seed.advec.invalid, sem login possível).
-- Não toca em nenhum dado real. Para remover tudo:
--   delete from public.volunteers where email like '%@seed.advec.invalid';
-- (histórico e conquistas deles saem junto, em cascata)
-- =============================================================
insert into public.volunteers (name, email, password_hash, areas, status, training_stage, avatar_preset, hobby, curiosity, skills)
values
 ('Marina Duarte',  'marina@seed.advec.invalid',  'seed-sem-login', '{video,edicao}', 'ativo', 4, 'av01', 'Surfar e tocar violão', 'Faixa preta de judô servindo na mídia', '[{"name":"DaVinci","level":3},{"name":"Iluminação","level":2}]'),
 ('Davi Santos',    'davi@seed.advec.invalid',    'seed-sem-login', '{fotografia}',   'ativo', 4, 'av02', 'Corrida de rua',          'Já fotografou um eclipse total',          '[{"name":"Lightroom","level":3},{"name":"Retrato","level":3}]'),
 ('Lucas Pimentel', 'lucas@seed.advec.invalid',   'seed-sem-login', '{edicao}',       'ativo', 4, 'av03', 'Games e café',            'Edita vídeo desde os 12 anos',            '[{"name":"Premiere","level":2},{"name":"Motion","level":1}]'),
 ('Bianca Moura',   'bianca@seed.advec.invalid',  'seed-sem-login', '{storys}',       'ativo', 4, 'av04', 'Dança',                   'Fala 3 idiomas',                          '[{"name":"Canva","level":3},{"name":"Reels","level":2}]'),
 ('Tiago Ferraz',   'tiago@seed.advec.invalid',   'seed-sem-login', '{video}',        'ativo', 4, 'av05', 'Churrasco',               'Já voou de parapente',                    '[{"name":"Câmera","level":2},{"name":"Drone","level":2}]'),
 ('Letícia Prado',  'leticia@seed.advec.invalid', 'seed-sem-login', '{criacao}',      'ativo', 4, 'av06', 'Ilustração',              'Desenha desde pequena',                   '[{"name":"Illustrator","level":2}]'),
 ('Seu Antônio',    'antonio@seed.advec.invalid', 'seed-sem-login', '{video,fotografia}','ativo',4,'av07', 'Pescaria',               'Serve na igreja há 30 anos',              '[{"name":"Experiência","level":3}]'),
 ('Gabi Nunes',     'gabi@seed.advec.invalid',    'seed-sem-login', '{storys,criacao}','ativo',3,'av11', 'Maquiagem',                'Sonha em dirigir um curta',               '[{"name":"Edição rápida","level":1}]')
on conflict (email) do nothing;

-- XP de exemplo, pelo ledger (níveis variados). Só roda para quem ainda não tem histórico.
do $$
declare r record;
begin
  for r in
    select v.id, v.email from public.volunteers v
    where v.email like '%@seed.advec.invalid'
      and not exists (select 1 from public.xp_ledger l where l.volunteer_id = v.id)
  loop
    insert into public.xp_ledger (volunteer_id, points, reason, source, created_by)
    values (r.id,
      case r.email when 'marina@seed.advec.invalid' then 620 when 'davi@seed.advec.invalid' then 410
                   when 'lucas@seed.advec.invalid' then 180 when 'bianca@seed.advec.invalid' then 95
                   when 'tiago@seed.advec.invalid' then 900 when 'leticia@seed.advec.invalid' then 40
                   when 'antonio@seed.advec.invalid' then 1250 else 15 end,
      'Dados de exemplo', 'ajuste', 'seed');
  end loop;
end $$;
