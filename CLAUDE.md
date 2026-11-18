# ConduzPT - instrucoes para o Claude

## O projeto
Jogo de conducao com simulacao realista de ruas reais, a comecar por Lisboa. Um instrutor
no jogo da direcoes (texto, e voz se existir voz portuguesa no sistema) e o jogador segue
as ruas reais. Prototipo em **Godot 4.4**, renderer **Compatibility**, GDScript.
Repositorio **privado**: a ideia nao deve ser descrita publicamente com mais detalhe do que
"jogo de conducao com simulacao realista de ruas reais".

## Quem e a utilizadora
Aisha, estudante de Psicologia em Lisboa, **principiante em programacao e em Godot**.
Escreve em **portugues europeu** - responder sempre em PT-PT. Usa um **MacBook** (Intel UHD 617,
placa grafica fraca) e o Godot com a interface em portugues. So tem browser (sem app Claude
no computador): **nao consegues correr o Godot** nem ver o jogo.
Quer ritmo rapido: entregar a **versao maxima** de cada ficheiro e varias melhorias por ronda,
mas sem passos obscuros. Nao tem dinheiro para pagar colaboradores nem assets.

## Como se entrega trabalho
A utilizadora copia os ficheiros do repositorio (Code -> Download ZIP) para a pasta do projeto
Godot e escolhe "substituir". Por isso:
- Todos os `.gd` e `.json` ficam na **raiz** do repositorio, tal como em `res://`.
- Nunca renomear nem mover ficheiros sem avisar (os scripts carregam-se uns aos outros por
  caminho: `res://car.gd`, `res://route_guide.gd`, `res://traffic.gd`, `res://minimap.gd`,
  `res://fly_camera.gd`, `res://street_signs.gd`).
- Ao acabar, dizer em 3-6 linhas: o que mudou, que ficheiros copiar, o que ela deve ver ao
  correr (Cmd + B) e que linha de erro copiar se algo falhar.

## Ficheiros
- `cidade.tscn` - cena principal: Node3D com `city_loader.gd`, `Json Path = res://lisboa.json`.
- `city_loader.gd` - le o JSON; cria chao, ruas (shader de asfalto), passeios (shader de calcada
  portuguesa), marcas (tracejado, bermas, passadeiras), edificios (shader pombalino: janelas,
  cornijas, res-do-chao, telhados de telha), arvores e candeeiros (MultiMesh), placas, ceu, luz,
  MSAA 2x (export `antialiasing`), colisoes; cria o carro e o instrutor.
- `car.gd` - CharacterBody3D (modo FLOATING). Conducao realista: motor (I), embraiagem (Shift),
  mudancas 1-5/R/N, caixa automatica (G), cinto (K), travao de mao (Espaco, alterna), piscas (Z/X),
  rpm e som do motor (AudioStreamGenerator), o motor vai abaixo. Camara do condutor (C troca),
  olhar Q/E/B, espelho retrovisor (M), painel, lista "antes de arrancar", ajuda (H).
  `penalty` (pontos perdidos), `blinker`, `warn(msg, pts)`, `place_at()`.
- `route_guide.gd` - grafo das ruas (AStar2D), percurso, instrucoes, voz (TTS, so se a opcao do
  projeto estiver ligada), HUD, pontos, verifica o pisca nas curvas, soma `car.penalty`,
  recalculo se sair do percurso. Teclas P (novo percurso) e T (repor o carro).
- `traffic.gd` - carros IA (AnimatableBody3D) que seguem o grafo, pela direita, travam se houver
  alguem a frente.
- `minimap.gd` - mini-mapa.
- `street_signs.gd` - placas com nomes reais das ruas, sentido proibido, limite 50 (MultiMesh +
  Label3D com visibility_range).
- `fly_camera.gd` - camara livre (Drive Mode desligado).
- `lisboa.json` / `exemplo.json` - dados. `tools/osm_to_json.py` converte OSM XML em JSON
  (x = este, z = sul; norte = -Z). Dados (c) OpenStreetMap contributors (ODbL).

## Regras de codigo
- **Indentar com TABS** (nunca espacos) em GDScript.
- Godot 4.4: evitar `:=` quando o valor vem de um Variant (usar tipo explicito); usar `clampf`,
  `absf`, `minf`, `maxf` em vez de `clamp` etc.
- Compatibility renderer: sem SSAO/SDFGI/volumetric fog; manter coisas leves (placa fraca).
- Nao ha testes automaticos nem Godot neste ambiente: ler o codigo com cuidado e pedir a
  utilizadora que copie a **primeira linha vermelha** do separador Erros (e as linhas da Saida
  que comecam por "Cidade criada", "Instrutor", "Transito", "[transito]").
- Verificar sempre que `git diff` nao inclui ficheiros que ela nao devia receber.

## Estado e problemas conhecidos
- Funciona: cidade de Lisboa (Baixa, 130 ruas, 657 edificios), carro, colisoes, instrutor,
  mini-mapa, pontos, arvores, ceu.
- Transito corrigido (era `sync_to_physics = true` no AnimatableBody3D, que prendia os carros
  na origem). `traffic.gd` ainda escreve diagnostico "[transito] ..." de 3 em 3 s.
- A conducao realista, os graficos novos e as placas ainda nao foram confirmados pela utilizadora.
- Voz do instrutor: so funciona se o macOS tiver voz portuguesa instalada (ela nao tem espaco).

## Proximos passos (ideias, por ordem)
2. Percursos fixos com nome (ex.: Rossio -> Praca do Comercio): exige descarregar area maior
   no Overpass e atribuir coordenadas.
3. Semaforos e prioridades nos cruzamentos.
4. Mais graficos (texturas, mobiliario urbano) - limitado por nao haver assets.
