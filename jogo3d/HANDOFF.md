# HANDOFF DO CONDUZPT: ler tudo antes de mexer

Preparado a 24 de dezembro de 2026. Substitui o handoff de 23 de dezembro no que toca ao **estado atual**.
As fases de longo prazo do anterior continuam a servir de lista (`HANDOFF_ANTERIOR_23dez.md`, nesta pasta).

## 1. Regras da Aisha
- **Melhorar não é remover.** Não apagar funções, modos, mapas, teclas nem ficheiros. Se algo tiver de sair, perguntar antes.
- **Corrigir o sistema inteiro**, nos dois mapas, ao perto e ao longe. Nunca só o sítio da captura.
- O Mac dela tem placa **Intel UHD 617** (fraca). A qualidade "Baixa" é o caso real. Medir o custo de tudo.
- Português europeu simples. Ela é principiante em programação.
- Não entregar às cegas: correr o jogo, capturas antes/depois (também de sítios que ela não fotografou), e dizer o que não foi testado.
- Ser honesto: lojas e prédios **não** são cópias foto a foto dos verdadeiros.
- Cada versão é um **ficheiro novo com nome novo**. Nunca uma pasta para substituir a dela.
- Não gosta de low-poly nem de prédios "de papel". Quer realista, denso e quente, "tipo Civilization VII, mas não só visto de cima".
- Não publicar, não contactar escolas nem financiadores, e não gastar créditos dela sem autorização.
- Não mexer na versão Godot (ficheiros `.gd` na raiz) nem usar o ramo `main` como base.

## 2. Versão atual
- **Jogo:** `ConduzPT-centro-lisboa.html` (57 MB; zip de 40 MB), entregue a 24 de dezembro. Abre com duplo clique, sem internet.
- **Anterior:** `ConduzPT-lojas-reais.html`. Fica guardado, sem alterações.
- **Não confundir:** `jogo3d/ConduzPT.html` no repositório (30 MB) é ainda mais antigo.
- **Código:** repositório privado `aishaaismaiil/ConduzPT`, ramo `claude/confident-cerf-hndxlw`, pasta `jogo3d/`. O HTML novo não está no repositório: reconstrói-se.
- **Não dar o HTML a uma IA:** quase tudo são dados. Dar a pasta `codigo/src`.

Reconstruir (precisa dos `assets` do repositório; não vêm neste zip):

```bash
cd jogo3d && python3 tools/construir.py assets assets/three ConduzPT-NOME-NOVO.html assets/fundo.webp
```

### Código (1047 linhas de JavaScript, muitas delas muito compridas, + `pagina.html`)
| Ficheiro | Linhas | O que tem |
|---|---|---|
| `1_base.js` | 138 | qualidade (`QUAL`), luz, nevoeiro, material do mundo (`matMundo`) |
| `2_mundo.js` | 179 | mapa (`lerMapa`), chão por blocos (`verChao`, `altura`), marcas, árvores |
| `3_edificios.js` | 276 | prédios, lojas (`lojaPerto`, `lojaLonge`, `categoriaLoja`), placas, prédios ao longe |
| `4_carro.js` | 94 | condução, colisões, espelhos, limite do mapa (`BORDA`) |
| `5_vida.js` | 228 | trânsito (`Condutor`), pessoas (`Peao`), elétricos, `arcosPerto`, carros parados |
| `6_jogo.js` | 132 | percurso, regras, menu, ciclo do jogo, cidade distante (`fazLonge`) |

Usa three.js **r128**. x = este, z = sul. Para confirmar que leste tudo: `categoriaLoja`, `arcosPerto` e `fazLonge` existem.

### Teclas
W A S D ou setas: conduzir. C: vista. Z / X / V: piscas. Q / E / B: olhar. Espaço: travão de mão. G: caixa automática/manual
(R sobe, F desce, Backspace marcha-atrás). H ou Enter: buzina. T: voltar à estrada. U: som. **I: FPS.**

## 3. As respostas dela ao teste de 23 de dezembro e o que foi feito
| Queixa | Feito | Estado |
|---|---|---|
| 1. Não anda fluido | Menos para desenhar (Rua da Prata: 307 para 226 desenhos, cerca de 1010 mil para 666 mil triângulos; medido em pontos diferentes da mesma rua, por isso é só uma indicação), blocos abertos aos poucos, resolução que se ajusta | **FPS no Mac dela por medir** |
| 2. Vira demais; atraso a arrancar e travar | Toque de 0,3 s a 50 km/h: 10,3° para 2,0°. Arranque (até 2 km/h): 0,27 s para 0,13 s. 0 a 30 km/h: 2,8 s para 1,7 s | Medido aqui; sensação por confirmar |
| 3. Espelhos não enchem, rua desfocada | Vidros medidos no modelo; os três enchem a moldura | Visto em captura ampliada |
| 4. Ruas sem estrada ou onde não se entra | Mapa refeito; Rua do Alecrim já dá | Centro: 117 de 3733 troços ainda sem estrada |
| 5. Lojas irreais, portas no ar | Porta no chão, interior visível, tipo real quando existe no OpenStreetMap | Visto; fachadas não são cópias |
| 6. Chão azul, fim da cidade, água, pontes | Centro de 3,4 x 2,6 km, Tejo, Ponte 25 de Abril e Cristo Rei ao longe | O mapa ainda acaba, com barreiras de obras |
| 6. Pessoas andam de forma estranha | Tronco direito, cabeça nivelada, braços naturais | Visto em captura |
| 7. Cidade viva e desempenho | Pessoas e carros passam a nascer perto dela (30 e 22 em "Baixa") | Por confirmar com ela |

**Ela ainda não deu opinião sobre esta versão.**

## 4. Problemas conhecidos
1. No centro, 117 troços sem estrada: em 1786 troços residenciais são 50, e em 670 de serviço são 65. Há 48 m com obstáculos.
2. O condutor automático de teste sobe passeios e bate em carros e postes. A causa provável é entrar depressa nas curvas
   (cerca de 38 km/h), mas **não está provado**. Nunca completou um exame.
3. O percurso de exame testado em Chelas tem 5,7 km; o do centro, 3,8 km. O alvo era 2 a 4 km.
4. Pontes e viadutos dentro do mapa não foram verificados um a um. "Ultra", "Alta" e "Média" também não.
5. A aula só foi aberta e espreitada em Chelas; não foi feita até ao fim. No centro não foi testada.
6. Algumas lojas têm o tipo adivinhado pelo nome, quando o mapa não o diz.
7. As floreiras são simples demais (caixas verdes). Alguns prédios mudaram de cor em relação à versão anterior.
8. A Rua Augusta, a do Ouro e a Garrett: falta decidir com ela que trechos são pedonais e se dão falta no exame.
9. **Antes de publicar:** trocar a carrinha (`t_util.glb`, "Utility C150"), que vem de um jogo comercial.

## 5. Armadilhas técnicas já descobertas (não repetir)
- Sortear pessoas e carros só com `arcosPerto`. Sortear no mapa inteiro deixa as ruas vazias.
- `altura()` não pode abrir blocos longe do jogador. Com o mapa novo, os elétricos distantes faziam cada passo custar 25 ms; ficou em 1,7 ms.
- Superfícies ásperas quase sem brilho especular. Contra o sol, árvores e passeios ficavam brancos.
- `InstancedMesh.setColorAt` tem de vir **antes** de `count = 0`.
- O carro é escondido ao desenhar os espelhos; senão aparece uma mancha no vidro.
- `mapa.py` pode prender na triangulação: cada bloco tem um limite de 25 s e uma alternativa.
- O rio vem da linha de costa (`rio.py`). Sem isso a água cobria a terra.

Fazer um mapa novo, por ordem: `alarga.py` / `osm_to_json.py --origem`, `rio.py`, `mapa.py`, `lojas_tipo.py`, `luz.py`, `longe.py`.

## 6. Como testar
- Com Playwright e `?teste&percurso=3&q=baixa` no endereço; `passo(1/30)` avança o jogo à mão.
- O teste usa placa gráfica simulada: serve para erros, capturas e contagens, **não** para FPS reais.

## 7. Próximos passos, por ordem
1. Receber dela os FPS, a sensação da direção e capturas com nome de rua.
2. Se travar: descobrir se é a placa (baixar resolução, desenhos, espelhos) ou o processador, antes de cortar aspeto.
3. Resolver os 50 troços residenciais sem estrada e provar a causa das batidas do condutor automático.
4. Completar um exame e uma aula inteiros em cada mapa.
5. Cidade viva: floreiras melhores, mais variedade de pessoas e carros, esplanadas com gente.
6. Mais Lisboa à volta, com blocos carregados só quando são precisos (o ficheiro já tem 57 MB).
7. Depois: HUD, missões, som e voz do instrutor.

## 8. Perguntas a fazer à Aisha antes da próxima ronda grande
1. Que número de FPS aparece com a tecla I, parada e a conduzir, em cada mapa?
2. A direção está boa, ou ainda vira demais (ou agora de menos)? E o arranque e a travagem?
3. Os três espelhos estão bem no teu ecrã?
4. Em que rua não conseguiste entrar, ou viste chão azul ou linhas tortas? (captura com o nome da rua)
5. As ruas já parecem vivas?
6. Conduzir na Rua Augusta deve dar falta no exame?

## 9. Mensagem para colar noutra conversa
> Lê o HANDOFF.md inteiro e a pasta codigo/src. Confirma-me o número de linhas do JavaScript e 3 funções que reconheces, e
> faz-me as perguntas da secção 8 antes de mexeres em alguma coisa. Não removas nada. Entrega um ficheiro novo com nome novo.
