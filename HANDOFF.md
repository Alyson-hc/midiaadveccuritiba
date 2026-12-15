# HANDOFF — Gamificação de voluntários (Fases 1, 2 e 3)

## Objetivo
Evoluir o módulo de voluntários para perfil estilo card de jogo (avatar, nível, barra de XP, habilidades, hobby,
curiosidade), XP com histórico auditável e presença confirmada pelo líder. Mobile-first. Nada existente foi apagado.

## O que foi feito (Fase 1)
- **Banco** (`SUPABASE_GAMIF_FASE1.sql`, aditivo e re-executável): colunas de perfil em `volunteers`; `xp_ledger` (só-insert,
  com estorno); `gamif_config` (valores de XP e curva editáveis); `achievements` (conquistas de nível, com data);
  `event_signups.attended_at/by`. Triggers antigos (+50 ao confirmar, nota×20) trocados por triggers que gravam no ledger.
  XP já existente vira a linha "inicial" do ledger (não soma de novo).
- **Regras padrão**: presença confirmada +50 · confirmar com 1+ dia de antecedência +10 · treinamento concluído +100 · retorno do líder nota×20.
- **App** (`src/index.html`):
  - bloco `<gamif-rules>`: regras puras (nível, barra, estorno, validação) — testadas.
  - Voluntário: card do jogador na Início, abas **Time** (grade de avatares + filtro por área + perfil público) e **Perfil**
    (card, como ganhar XP, conquistas, histórico), editor (foto ou 12 avatares ilustrados, hobby, curiosidade, habilidades, opt-out do ranking),
    comemoração com confete ao subir de nível (1x por aparelho, respeita "reduzir movimento").
  - Líder: botão **Presença** na escala (lança/estorna XP), painel de XP no perfil do voluntário (lançamento manual com motivo obrigatório + estorno),
    aba **Gamificação** em Voluntários (editar regras e curva, ver últimos lançamentos).
  - Editar XP no cadastro agora vira lançamento "ajuste" no ledger (nunca XP solto).
- **Avatares**: `avatars/av01..av12.jpg` (ilustrações geradas no Higgsfield, ~320px, ~20 KB cada; 12 créditos).
- **Testes**: `npm test` (node --test, sem dependências) — 12 testes de nível, curva, estorno, validação, avatar, habilidades.

## Como ativar / testar
1. Supabase → SQL Editor → rode `SUPABASE_GAMIF_FASE1.sql`. (Opcional: `SUPABASE_GAMIF_SEED.sql` para dados de exemplo; remoção no topo do arquivo.)
2. `npm install && npm test && npm run build` e publique (o `index.html` da raiz é gerado e vai commitado).
3. No celular: entre como voluntário → Início (card) → Time → Perfil → Editar meu perfil.
4. Como admin: Voluntários → Escalas → abra um evento de hoje/passado → **Presença** num confirmado → XP entra, barra anda; se cruzar o limite, a pessoa vê a comemoração ao abrir o app.
- Sem rodar o SQL o app continua funcionando como antes (a gamificação nova só mostra erro amigável ao salvar).

## Limites conhecidos
- O app não usa Supabase Auth e o RLS é aberto (como no resto do sistema): "voluntário não pontua a si mesmo" vale na interface e nos triggers
  (ponto de escala só com `attended_at`; ledger imutável), mas não é blindagem contra quem usar a API direto. Próximo passo seguro: Supabase Auth + policies por papel.
- A comemoração de nível é por aparelho (localStorage); a conquista "Chegou ao nível N" é gravada no banco pelo trigger.

## Fase 2 — conquistas, reconhecimento, ranking (feito)
- `SUPABASE_GAMIF_FASE2_3.sql` (rode DEPOIS da Fase 1): tabelas `recognitions`, `rewards`, `swap_requests`; colunas `volunteer_confirmed_at`/`checked_in_at`
  em `event_signups`; `notify_gamif` em `gamif_config`; função `gamif_check_achievements` (conquistas automáticas persistidas, com data):
  primeira escala, 5/10/25 escalas, 4 semanas seguidas, 5 check-ins, treinamento, reconhecido + `nivel_N` (da Fase 1). Backfill de quem já serviu.
- Arte das conquistas: `badges/*.jpg` (8 medalhões gerados no Higgsfield, 9 créditos; total usado no projeto: 21 de 60).
- Ranking (aba **Time → Ranking**): mensal (padrão) ou geral, filtro por área, só os 5 primeiros + posição de quem olha, **nunca os últimos**,
  respeita opt-out e ignora a linha "XP anterior". Mural (**Time → Mural**): reconhecimentos e brindes.
- Líder (Voluntários → Gamificação → **Reconhecer**): kudos com mensagem e XP bônus opcional (0/10/25/50, lançado pelo banco), registro de brindes entregues.

## Fase 3 — celular e líder (feito)
- Voluntário, em **Início** e **Escalas** ("Suas próximas escalas"): **Vou estar lá** (+10 XP se 1+ dia antes), **Fazer check-in** (no dia), **Pedir troca** (com motivo), cancelar pedido.
  Regra mudou vs Fase 1: o bônus de antecedência vem desse toque, não do líder mudar o status.
- Líder: na linha da escala aparecem "check-in ✓" e "pediu troca · resolver" ao lado de **Presença** (que lança o XP). Gamificação → **Parados**
  (há quanto tempo cada um não serve; filtros: área, 14/30/60/90 dias, habilidade) e **Trocas** (fila de pedidos).
- Avisos por WhatsApp (Gamificação → Regras → "Avisar por WhatsApp", **desligado por padrão**): lembrete na véspera e parabéns por conquista (últimos 2 dias),
  pelo canal Evolution que já existe; idempotente via `whatsapp_log`. Só dispara com o app aberto por alguém (mesmo modelo do lembrete do dia).
- PWA: `manifest.webmanifest`, `sw.js`, `icons/`. Instalável ("Adicionar à tela inicial"). HTML sempre rede-primeiro; avatares/conquistas em cache. Sem modo offline de dados.
- Testes: `npm test` — 19 testes (inclui ranking, ações da escala, parados, mensagens).

## Como ativar tudo
1. Supabase → SQL Editor: `SUPABASE_GAMIF_FASE1.sql`, depois `SUPABASE_GAMIF_FASE2_3.sql` (opcional: `SUPABASE_GAMIF_SEED.sql`).
2. Publicar (o `index.html` da raiz já vem compilado nesta branch).
3. Celular: abrir o site → menu do navegador → "Adicionar à tela inicial".

## Limites conhecidos / pendências
- Segurança: sem Supabase Auth e com RLS aberto, as regras anti-fraude valem na interface e nos triggers, não contra quem chamar a API direto. Próximo passo: Supabase Auth + policies por papel.
- Estornar presença desfaz o XP mas **não revoga** conquistas já concedidas.
- "Pontualidade" virou "Sempre presente" (5 check-ins no dia): os eventos não têm horário, então não dá pra medir atraso.
- Troca: o sistema registra e avisa o líder; a escolha do substituto segue manual (use "Parados" e a escala).
- Não testado contra o Supabase real (só com mock no navegador + testes das regras). Faça o teste de ponta a ponta depois de rodar os SQLs.
