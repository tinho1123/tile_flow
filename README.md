# Sugar Loop: Sweet Sort Puzzle

Puzzle de esteira com doces coloridos, feito em Godot 4.5.

## Como se joga

- Toque num doce **livre** (sem nada por cima) e ele vai para a esteira.
- A esteira gira em volta do tabuleiro. Quando um doce passa pela caixa da mesma cor, ele entra.
- Três doces fecham a caixa, que recebe a próxima cor da fila e pinta um pedaço da imagem do capítulo.
- Cada cor tem um formato próprio (círculo, quadrado, estrela, coração...), para quem não distingue bem as cores.
- A esteira tem capacidade limitada. Se ela ficar lotada e der uma volta inteira sem entregar nada, você perde.
- Esvazie o tabuleiro e a esteira para vencer.

Todo nível tem solução garantida: o gerador escolhe uma ordem válida de remoção e monta a fila de caixas a partir dela.

A cada 5 níveis (um capítulo) uma imagem em pixel art fica completa.

## Obstáculos

- **Doce embrulhado** (a partir do nível 8): mostra quantas caixas faltam fechar para ele abrir. Se o jogador ficar sem jogada, os embrulhos abrem sozinhos.
- **Doce arco-íris** (a partir do nível 14): doce extra que, ao passar por uma caixa, puxa da esteira os doces daquela cor.

Um tutorial guiado (mão apontando e balões) ensina os primeiros passos e apresenta cada obstáculo e o primeiro booster.

## Estrutura

| Arquivo | Papel |
| --- | --- |
| `scripts/level_gen.gd` | Gera o tabuleiro em camadas, a ordem de solução e a fila de caixas |
| `scripts/flow_model.gd` | Regras: esteira, caixas, vitória e derrota (sem tela) |
| `scripts/main.gd` | Layout, toque, HUD, combos e ligação entre eventos, efeitos e sons |
| `scripts/board_3d.gd` | Mundo 3D: doces, esteira, caixas, partículas, luz e câmera |
| `scripts/round_box.gd` | Malha 3D arredondada dos doces e caixas |
| `scripts/sfx.gd` | Efeitos sonoros e música sintetizados por código |
| `scripts/candy_painter.gd` | Cores e formatos dos doces |
| `scripts/pictures.gd` | Imagens dos capítulos e quanto já foi pintado |
| `scripts/save_data.gd` | Moedas, vidas, boosters, recompensa diária e compras salvas |
| `scripts/monetization.gd` | Anúncios e compras (simulados) e regras de quando mostrar anúncio |
| `scripts/remote_config.gd` | Preços, recompensas e regras de anúncio ajustáveis |
| `scripts/ui_kit.gd` | Botões e painéis no estilo doce |
| `scripts/tutorial.gd` | Tutorial guiado e dicas que aparecem uma única vez |
| `tests/test_levels.gd` | Joga 300 níveis até o fim (com e sem boosters) e confere que todos são vencíveis |

## Monetização

Tudo pronto e **simulado**: o anúncio é uma tela de teste e a compra é uma confirmação. Para ativar de verdade, trocar as funções marcadas com `[REAL]` em `scripts/monetization.gd` pelos plugins do AdMob e do Google Play Billing.

- **Vídeo com recompensa (opcional):** continuar após derrota, dobrar moedas, booster grátis, vida extra, moedas grátis.
- **Anúncio entre níveis:** só a partir do nível 15, nunca na primeira sessão, só depois de vitória, no máximo a cada 3,5 min, nunca para quem já comprou algo.
- **Loja:** pacote inicial (oferta única de 48h entre os níveis 10 e 20), sem anúncios, moedas, kit de boosters, vidas infinitas.
- **Boosters:** Desfazer, Ímã e +2 lugares na esteira. Usar booster nunca deixa o nível impossível.
- **Retenção:** presente diário de 7 dias, vidas que recarregam (só perde ao desistir), níveis difíceis a cada 5.

## Build

A cada push na `main`, o GitHub Actions roda os testes, gera o APK e publica numa Release. Sem os secrets `ANDROID_KEYSTORE_*`, o APK é assinado com a chave de teste em `android/test.keystore`.

## Status

Fase 1 do GDD: protótipo jogável em 3D, com efeitos, combos, música e sons. Monetização implementada em modo simulado; tutorial e dois obstáculos.
