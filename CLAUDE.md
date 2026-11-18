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
  `res://fly_camera.gd`).
- Ao acabar, dizer em 3-6 linhas: o que mudou, que ficheiros copiar, o que ela deve ver ao
  correr (Cmd + B) e que linha de erro copiar se algo falhar.

## Ficheiros
- `cidade.tscn` - cena principal: Node3D com `city_loader.gd`, `Json Path = res://lisboa.json`.
- `city_loader.gd` - le o JSON; cria chao, ruas, passeios, linha tracejada, edificios (shader com
  janelas, normais planas), arvores (MultiMesh), ceu, luz, colisoes dos edificios; cria o carro
  e o instrutor.
- `car.gd` - CharacterBody3D (modo FLOATING), camara, colisoes, contador de batidas, `place_at()`.
- `route_guide.gd` - grafo das ruas (AStar2D), percurso, instrucoes, voz (TTS), HUD, pontos,
  recalculo se sair do percurso. Teclas R (novo percurso) e T (repor o carro).
- `traffic.gd` - carros IA (AnimatableBody3D) que seguem o grafo, pela direita, travam se houver
  alguem a frente.
- `minimap.gd` - mini-mapa.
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
- **Por resolver**: os carros do transito nao se veem a circular; no mini-mapa aparece um unico
  ponto azul (provavelmente todos parados no mesmo sitio). `traffic.gd` escreve diagnostico na
  Saida de 3 em 3 segundos ("[transito] ...") para perceber porque.
- Voz do instrutor: so funciona se o macOS tiver voz portuguesa instalada (ela nao tem espaco).

## Proximos passos (ideias, por ordem)
1. Corrigir o transito.
2. Percursos fixos com nome (ex.: Rossio -> Praca do Comercio): exige descarregar area maior
   no Overpass e atribuir coordenadas.
3. Semaforos e prioridades nos cruzamentos.
4. Mais graficos (texturas, mobiliario urbano) - limitado por nao haver assets.
