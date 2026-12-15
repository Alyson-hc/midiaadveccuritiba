# Plano: avatares + escalas (pedido de 15/12/2026)

Status: CONCLUÍDO (etapas 1–8).

## Pedido do usuário (resumo)
- Lugar próprio para personalizar o boneco (estilo criador de personagem de jogo).
- Seleção de funções (Áudio, Vídeo, Fotografia, Criação, Edição, Stories, "função habilitada") está feia.
- Escala: lançar escala está confuso; Broadcast/Telão/Transmissão/Câmeras e as cores de seleção feias.
- Ver escala: mostrar avatarezinhos da equipe com animação.
- Clicar no perfil da pessoa: avatar bonito em destaque.
- Palco do time: pessoa selecionada no MEIO, quase tela cheia.

## Etapas
1. Criador de boneco: tela cheia, preview grande no centro, abas com ícones (Rosto, Cabelo, Olhos, Barba, Roupa, Acessórios), grade de opções com miniaturas, paleta de cores redonda, botão aleatório. Rota/aba própria "Meu boneco" no perfil.
2. Funções habilitadas: cartões por área (ícone + cor da área), toggle visual com check, agrupados Broadcasting / Creative.
3. Paleta única de cores por área/função (tokens), substituir cores berrantes.
4. Montador de escala (admin): passo a passo (1 culto/data, 2 postos, 3 pessoas), cada posto como card com avatar do escalado, sugestão automática, barra de progresso "x/y postos".
5. Ver escala (voluntário): "Time de hoje" com avatares em fila, entrada animada (stagger), destaque do próprio usuário, função abaixo.
6. Perfil público: sheet com avatar grande, nível, XP, funções, histórico.
7. Palco do time: selecionado centralizado e grande (~80% altura), demais em fila atrás/lados, swipe/setas.
8. Build, testes (npm test), screenshots com harness (scratchpad harness6.cjs), commit, push no branch de dev, gerar zip para Alyson-hc.

## Componentes em src/index.html
BonecoCreator/AvatarMaker (~10761/11167), ProfileEditor (11231), TeamLineup (10664), StageFigure/TeamGrid (11357/11379), PublicProfileSheet (11449), MyShiftsPanel (11659), ShiftBoard (11878), EventDetailPanel (14360), EventEditor (13795).
