# Tile Flow

Puzzle de esteira com doces coloridos, feito em Godot 4.5. Nome provisório.

## Como se joga

- Toque num doce **livre** (sem nada por cima) e ele vai para a esteira.
- A esteira gira em volta do tabuleiro. Quando um doce passa pela caixa da mesma cor, ele entra.
- Três doces fecham a caixa, que recebe a próxima cor da fila e pinta um pedaço da imagem do capítulo.
- Cada cor tem um formato próprio (círculo, quadrado, estrela, coração...), para quem não distingue bem as cores.
- A esteira tem capacidade limitada. Se ela ficar lotada e der uma volta inteira sem entregar nada, você perde.
- Esvazie o tabuleiro e a esteira para vencer.

Todo nível tem solução garantida: o gerador escolhe uma ordem válida de remoção e monta a fila de caixas a partir dela.

A cada 5 níveis (um capítulo) uma imagem em pixel art fica completa.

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
| `tests/test_levels.gd` | Joga 300 níveis até o fim e confere que todos são vencíveis |

## Build

A cada push na `main`, o GitHub Actions roda os testes, gera o APK e publica numa Release. Sem os secrets `ANDROID_KEYSTORE_*`, o APK é assinado com a chave de teste em `android/test.keystore`.

## Status

Fase 1 do GDD: protótipo jogável em 3D, com efeitos, combos, música e sons. Ainda sem monetização e sem obstáculos.
