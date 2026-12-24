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
- Todos os `.gd` e `.json` ficam na **raiz** do repositorio, tal como em `res://`. Excecao: a pasta
  `texturas/` (copia-se a pasta inteira; o codigo funciona sem ela, com desenhos por codigo).
- Nunca renomear nem mover ficheiros sem avisar (os scripts carregam-se uns aos outros por
  caminho: `res://car.gd`, `res://route_guide.gd`, `res://traffic.gd`, `res://minimap.gd`,
  `res://fly_camera.gd`, `res://street_signs.gd`, `res://traffic_lights.gd`, `res://car_mesh.gd`,
  `res://trams.gd`, `res://quality.gd`, `res://menu.gd`, `res://chelas.json`, `res://terrain.gd`,
  `res://chelas_alturas.bin`, `res://lisboa_alturas.bin`, `res://pessoas.gd`, `res://objetos.gd`;
  pastas `pessoas/`, `carros/`, `objetos/` (modelos dela, ficam so no Mac dela)).
- Ao acabar, dizer em 3-6 linhas: o que mudou, que ficheiros copiar, o que ela deve ver ao
  correr (Cmd + B) e que linha de erro copiar se algo falhar.

## Ficheiros
- `cidade.tscn` - cena principal: Node3D com `city_loader.gd`, `Json Path = res://lisboa.json`.
- `menu.gd` - menu inicial: mapa (chelas.json / lisboa.json se existirem), partida (places, POIs
  primeiro: escolas de conducao), modo (exame / ida_volta / aleatorio / livre) e destino. Chama
  `city_loader.start_game(data, choice)`; `load_map(path)` le e guarda o JSON.
- `city_loader.gd` - le o JSON; cidade em BLOCOS de 160 m (camadas `_st(camada, ponto)` ->
  uma malha por bloco, grupos "chunk"/"chunk_far" com visibility_range; rasos sem sombra).
  Ruas com UV (UV.x -1..1 de berma a berma, UV.y metros) para marcas de pneus/valetas; lancis;
  calcada; paralelepipedos; edificios com cornijas, telhados de 4 aguas (convexos pequenos),
  estilos no alfa da cor (azulejos 0.35, varandas 0.75), vidro com reflexo; ceu com nuvens
  (NoiseTexture2D no sky_cover), ACES; arvores com copa fofa e jacarandas; candeeiros e
  pilaretes (MultiMesh por bloco); cria carro, instrutor, eletricos e o gestor de qualidade.
- `car_mesh.gd` - modelos por codigo (sem assets): `build_car(tipo, cor, cor_tejadilho, rodas)`
  (HATCH/SEDAN/VAN/TAXI, loft de secoes, 1 malha com 1 superficie por material), `build_wheel()`,
  `build_tram()`. Triangulos virados para fora com `tri(..., inside)` (frente = sentido horario).
- `trams.gd` - eletricos amarelos nas linhas reais (grafo proprio), `positions()` para o transito.
- `quality.gd` - graficos Auto/Baixa/Media/Alta (tecla F): escala 3D, MSAA, sombras, nevoeiro,
  distancias de visao, espelho. Auto baixa se < 28 FPS.
- `car.gd` - CharacterBody3D (modo FLOATING), carrocaria de car_mesh.gd num no `body` que inclina
  (molas: arfagem/rolamento), rodas que giram/viram, aderencia lateral (GRIP, pneus chiam),
  trepidacao nos paralelepipedos (`guide.cur_surface`), ponteiros 3D no tablier, buzina (Enter),
  som por buffer (motor com harmonicos, vento, piso, pneus, buzina). Motor (I), embraiagem (Shift),
  mudancas 1-5/R/N, caixa automatica (G), cinto (K), travao de mao (Espaco, alterna), piscas (Z/X),
  rpm e som do motor (AudioStreamGenerator), o motor vai abaixo. Camara do condutor (C troca),
  olhar Q/E/B, espelho retrovisor (M), painel, lista "antes de arrancar", ajuda (H).
  `penalty` (pontos perdidos), `blinker`, `warn(msg, pts)`, `place_at()`.
- `route_guide.gd` - grafo das ruas (AStar2D), percurso para lugares com nome real (`places`),
  instrucoes, voz (TTS, so se a opcao do projeto estiver ligada), HUD, pontos e multas, pisca nas
  curvas, limite por rua (`maxspeed`), multas por excesso de velocidade e sentido proibido,
  recalculo se sair do percurso. Recebe `map_data` (JSON inteiro). Teclas P e T.
  Modos: exame (partida -> rotunda mais perto -> Continente/supermercado -> partida), ida_volta,
  aleatorio, livre. `_build_steps`: rotundas ("saia na N.a saida", exit com pisca a direita, dicas
  de faixa interior), "mude para a faixa da esquerda/direita" (edge_lanes >= 2) com verificacao
  da faixa (`_in_lane`), dica de 2.a mudanca nas rotundas; pisca aceite se ligado perto (blink_ok).
- `traffic.gd` - carros IA (AnimatableBody3D) que seguem o grafo, pela direita, travam se houver
  alguem a frente, param nos semaforos vermelhos e no STOP.
- `traffic_lights.gd` - semaforos (posicoes reais do OSM; sem dados, cruzamentos com 4+ ruas),
  2 fases, linhas de paragem, sinais STOP/cedencia; multas a jogadora (vermelho, STOP).
  `stop_distance(de, para, falta, ja_parou)` para o transito.
- `minimap.gd` - mini-mapa.
- `terrain.gd` - RELEVO REAL: le `<mapa>_alturas.bin` (float32, grelha de 5 m, info em
  `data["terrain"]`: file, x0, z0, step, nx, nz) e da `h(x, z)` / `h2(Vector2)`. Feito por
  `tools/alturas.py mapa.json 5` (terrain tiles da Amazon/SRTM, host elevation-tiles-prod...
  permitido). TUDO usa `altura = ter.h(x,z) + offset`: city_loader (`_ribbon` parte trocos em 8 m,
  `_tri_sub` divide triangulos, chao em grelha de 10 m por blocos, edificios com base no ponto mais
  baixo - 1 m e UV.x = chao para o shader contar andares), car.gd (`_follow_ground`: altura,
  inclinacao, gravidade nas subidas, descai sem travao de mao e o motor vai abaixo), traffic.gd,
  trams.gd, traffic_lights.gd, street_signs.gd, route_guide.gd (linha amarela, marcador, T).
  Terrain3D 1.0.2 esta instalado no projeto dela mas ainda NAO e usado (ideia para o PC fixo).
- `pessoas.gd` - peoes nos passeios com modelos de `res://pessoas/` (.fbx/.glb, ex. MakeHuman ->
  Mixamo "Walking" In Place). Escala automatica pela altura, animacao em loop, atropelamento =
  multa 500 EUR e -100 pontos. Sem modelos, nao aparece ninguem (diz isso na Saida).
- Carros estacionados (city_loader `_add_parked_cars`): ruas residential/tertiary/... com >= 6 m,
  meio no passeio (half + 0.45), MultiMesh por bloco + caixas de colisao num StaticBody3D.
- car.gd ronda 9: som muito mais suave (senos graves, -10 dB, tecla U desliga), direcao menos
  sensivel e com retorno ao centro, camara mais atras (z 0.5) e FOV 70, espelhos laterais
  (SubViewports 200x130, atualizados a vez com o retrovisor).
- LOJAS REAIS: `data["shops"]` ({name, cat, pos}; cat = cafe/restaurante/bar/farmacia/banco/
  supermercado/pastelaria/correios/clinica/loja) -> city_loader `_add_shop_signs`: letreiro na parede
  do edificio mais perto (grelha de paredes 30 m), nome real em Label3D (grupo sign_text, 70 m),
  cor da marca (Continente, Pingo Doce, Lidl...), toldo nos cafes/restaurantes, cruz verde nas
  farmacias. Baixa: 1854 lojas; Chelas: 679. Ambos os mapas vem agora da API oficial do OSM
  (bocados juntos com tools/juntar_osm.py); a Baixa usa bbox 38.7040,-9.1480,38.7180,-9.1270.
- Pasta `carros/`: modelos reais (.glb/.gltf/.fbx, tambem em subpastas) para o TRANSITO
  (traffic.gd `_use_model`: 80% dos carros, comprimento 4,3 m, eixo maior -> Z, "inverter" no
  nome roda 180 graus, centrado e no chao). Sketchfab CC-BY em GLB (ela descarrega).
- Ronda 10: as pessoas apareciam em "T" (ela descarregou a personagem SEM animacao) -> pessoas.gd
  ignora modelos sem animacao e diz porque na Saida; 10 pessoas. O Auto da qualidade tinha descido
  para "Baixa" (sem espelhos, imagem pior): agora o Auto nunca desce abaixo de "Media" (so < 22 FPS)
  e os espelhos ficam sempre.
- ALTURAS DOS PREDIOS: `tools/alturas_predios.py mapa.json g613.shp g611.shp` usa o 3D-GloBFP
  (satelite, CC BY 4.0, figshare quadriculas 611 e 613, ficam no scratchpad) para os predios sem
  altura no OSM (`h_real` false). Baixa 95%, Chelas 93% com altura real. Ordem para refazer um mapa:
  osm_to_json.py -> alturas.py (terreno) -> alturas_predios.py. Creditos em CREDITOS.md.
- LiDAR DGT FEITO: ela descarregou MDS-2m (70 blocos) e MDT-2m (64 blocos) do Aeroporto ao rio e
  partilhou um zip no Google Drive (link no historico; hosts drive.google.com e
  drive.usercontent.google.com permitidos; descarregar com curl + confirm=t&uuid). `tools/lidar.py
  mapa.json pasta_tif` substitui o terreno (`_alturas.bin`, grelha 5 m, media 3x3 do MDT) e poe a
  altura de cada predio (percentil 85 de MDS-MDT, `h_src: lidar`) e de cada arvore ([x, z, h]).
  Baixa: 5114/5173 predios; Chelas: 3577/3751. Ordem: osm_to_json -> alturas.py -> alturas_predios.py
  -> lidar.py. Os .tif ficam no scratchpad (nao vao para o repositorio).
- MODELOS DELA (recebidos por Google Drive, ficam no scratchpad obj_dl): carros = chevrolet_malibu,
  daihatsu_ayla (158k tri -> recomendado como meu_carro), lowpoly_generic_suv, off_road/utility
  (burnout), vaz-2101, generic_town_bus (11 m), toyota_altezza (405k, fora do transito),
  team_fortress_2 (6 carros num ficheiro -> rejeitado pela proporcao). Objetos = motorcycle,
  trotinete, trash_can (4 contentores = ecoponto), mail_box, streetlamp, pedestrian_traffic_light,
  two_piece_manhole_cover, chafariz_ml3, + cityscene_lisbon, lisbon_building, portuguese_palace,
  torre_de_belem, road_modular, tree_low_poly (nao usados) e Bench.usdz (USDZ nao suportado).
- `car_mesh.flatten_scene(scene, tamanho, pela_altura, inverter)`: junta as pecas de um .glb numa
  malha (por material+formato), com tamanho real, centrada e no chao. Usado em traffic.gd (carros
  4,3 m, "bus" 11 m; rejeita largura > 0,62 x comprimento e > 150k triangulos), car.gd (meu_carro,
  visto so na camara de fora) e `objetos.gd` (reconhece pelo nome: trotinete, mota, lixo, correio,
  candeeiro com braco para a estrada, semaforo_peoes, tampa, chafariz; MultiMesh por bloco).
  city_loader: `obj`, `crossing_spots`, `shop_fronts`, `_place_objects(data)`.
- Entrega: dizer-lhe para copiar TUDO o que esta no ZIP e substituir (ela nao quer listas longas).
  NUNCA pôr pastas `carros/`, `pessoas/` ou `objetos/` no repositorio: o "Substituir" do Finder
  apagaria os modelos dela. Instrucoes dos modelos em MODELOS_LEIA-ME.md (raiz).
- `street_signs.gd` - placas com nomes reais das ruas, sentido proibido, limite 50 (MultiMesh +
  Label3D com visibility_range).
- `fly_camera.gd` - camara livre (Drive Mode desligado).
- `lisboa.json` / `exemplo.json` - dados. `tools/osm_to_json.py` converte Overpass JSON (ou OSM XML)
  em JSON (x = este, z = sul; norte = -Z), com roads (maxspeed, surface, lanes, lanes_fw, lanes_bw,
  turn_lanes, roundabout), paths, buildings (color),
  trams, signals, crossings, stops, trees, places (POIs primeiro: escola de conducao, supermercado,
  centro comercial...), monuments, areas e water (triangulos, via
  shapely). Pergunta Overpass em `tools/overpass_lisboa.txt`. O overpass-api.de recusa ligacoes
  deste ambiente (reset no TLS): a utilizadora descarrega no browser e carrega no GitHub.
  Dados (c) OpenStreetMap contributors (ODbL).

- `texturas/` - texturas CC0 do Poly Haven (1K): asfalto (cor/normal/rugosidade), paralelos,
  reboco (so cor, usado como claro/escuro), telhas, e `ceu.hdr` (carregado com Image.load_from_file
  para evitar problemas de compressao HDR no Compatibility). O ambiente tem acesso a
  api.polyhaven.com e dl.polyhaven.org. Ruas tem UV2 em metros + tangentes para o normal map.
- Tablier: `car.gd` desenha o quadrante numa SubViewport (640x240) posta num QuadMesh atras do
  volante; alavanca das mudancas em H na consola; painel no ecra so com tecla V ou camara de fora.

- Ronda 11 (queixa: carros "podres", passeio plano, poucos sinais, texturas basicas):
  `car_mesh.flatten_scene` normaliza normais/tangentes (`_fix_normals`) - os modelos escalados ficavam
  com sombreado estragado. PASSEIOS ELEVADOS: `SIDEWALK = 0.15`; em `_add_roads` cada troco tem
  calcada rasa por baixo (road_height - 0.07) + passeio elevado (half+0.25..half+2.2) + lancil +
  faces verticais (`_wall`), cortados perto dos cruzamentos (nos com >= 3 vizinhos, raio
  meia-largura + 2.6) onde ha um disco de asfalto. `walk_y(p)` (publico) da a altura de quem esta
  no passeio (usado por objetos, pilaretes, letreiros, pessoas.gd). SINAIS NOVOS em street_signs.gd:
  limite real (maxspeed), H7 passadeira (`crossings` = crossing_spots), D4 rotunda + cedencia,
  H3 sentido unico, C15 proibido estacionar (primary/secondary/trunk). FACHADAS MODERNAS: predios
  >= 28 m e >= 300 m2 tem estilo 0.95 -> shader usa `texturas/fachada_moderna_1..4.jpg`
  (ambientCG CC0) e terraco de cimento (Chelas ~200 predios, Baixa ~8).
  Pendente: autoestradas (2.a Circular/A1) com placas azuis (`destination` do OSM); pessoas em T
  (pedir a pasta `pessoas` num zip no Drive); Bench em .glb.

- Ronda 12 (o jogo ficava preso a carregar): o disco do Mac dela estava 100% cheio (limpamos caches e
  instaladores; manter >= 5 GB livres). `car_mesh.flatten_cached` (lembra modelos recusados em
  user://modelos_cache/*.nao), recusa por triangulos (`max_tris`) e proporcoes (`max_ratio` 0.55 e
  < 0.28: ficheiros com varios carros, ex. team_fortress 6 carros, chevrolet 2 carros) ANTES de juntar;
  deteta a frente dos veiculos (`_front_is_plus_z`: o capo e mais baixo; sem certeza, regra glTF +Z)
  -> acabou o "transito de marcha atras". traffic.gd: comeca com carros por codigo e troca pelos reais
  com o jogo a correr (await), max 2 autocarros, velocidade <= limite da rua, travagens suaves.
  objetos.gd MAX_TRIS por tipo; objetos sem sombra e ate 220 m. `on_asphalt(p)` (road_grid): passeios,
  sinais, candeeiros e carros estacionados nao vao para cima de outras ruas. Mapa a cores (minimap.gd):
  J = mapa grande com nomes, L = linha amarela na estrada (desligada por defeito). Nome da rua no HUD.
  Predios: medidas de janelas/andares por predio + mais cores. 1.a mudanca ate ~38 km/h.
  Pessoas: escolhe a animacao mais comprida e escreve-a na Saida (ainda por confirmar).
  Ela pode receber ficheiros soltos por SendUserFile (o repositorio privado da 404 no browser dela).

- Ronda 13: BATIDAS tipo GTA (car.gd `_crash`: ricochete, `knock`, `damage` 0-100 -> menos forca,
  fumo CPUParticles >= 60 %, motor para a 100 %, som, tremor da camara; `repair()` no T/place_at;
  traffic.gd `hit()`: carro atingido fica parado (`stun`), empurrado (`off`) e rodado (`spin`)).
  AGUA: city_loader `water_grid` + `in_water(p)`; car.gd `_check_water` (salpicos, som, afunda, motor
  morre). A PE: tecla O -> `a_pe.gd` (CharacterBody3D, W/S, A/D, rato, Shift corre, pes no passeio
  via walk_y); car.gd `driving` false ignora teclas. VIAS RAPIDAS (trunk/motorway): rails em vez de
  passeios. PLACAS AZUIS: `tools/destinos.py mapa.json osm_bruto.json` junta "dest"/"dest_ref" (tag
  destination do OSM) as ruas (Chelas: 191); street_signs `_direction_signs` -> painel azul com os
  destinos reais no inicio de cada ramal.

- Ronda 14: Poly Haven CC0 (eu descarrego, ela nao precisa): texturas/relva_*, calcada_normal/
  rugosidade, reboco_normal, telhas_normal, betao_* -> GRASS_SHADER (parques e chao, normal em xz),
  calcada com relevo, predios com relevo de reboco/telhas (NORMAL a partir de wnorm, com FRONT_FACING).
  (O banco de jardim foi retirado: ela viu um banco gigante. objetos.gd ainda le modelos_extra/ se existir.)
  Ela tinha uma MISTURA de versoes (ficheiros soltos de rondas diferentes): entregar sempre o ZIP
  COMPLETO (git archive HEAD -> scratchpad -> SendUserFile). Sol: shadow_bias 0.03/normal 0.8;
  car.gd `_build_contact_shadow` (sombra de contacto por baixo do carro).
  Entrega por zip no scratchpad via SendUserFile (pastas texturas e modelos_extra + .gd).

- Ronda 15: PC fixo dela = i5-3470 + Intel HD Graphics (2012), 8 GB: mais fraco que o Mac, nao serve
  (sugerido GTX 1050 Ti usada ~70 EUR). Visao dela: simulador de EXAME em Lisboa com "dicas locais".
  ZONAS ARMADILHA (route_guide `_find_traps`/`_add_trap`, `traps`): rotunda com 2+ faixas, carris de
  eletrico, subida/descida > 7 %, paralelepipedo, limite que baixa, entrada em via rapida, STOP/
  cedencia, cruzamento sem sinais em rua calma (prioridade a direita); max 1 a cada 120 m; dica a 80 m
  (warn + voz), laranja no mapa. Armadilhas a mao: res://armadilhas.json [{"pos":[x,z],"texto":...}].
  a_pe.gd: personagem visivel (1.o modelo animado de pessoas/, anda/para/corre), camara por tras, C troca.
  Proxima ronda prometida: visual estilizado (ou prototipo cozy) - ela deixou-me escolher.

- Ronda 16 (ela viu 1 FPS): sinais de street_signs passaram a MultiMesh por blocos (via loader,
  grupo "chunk_obj", sem sombra, 250 m) - antes eram milhares desenhados sempre; objetos no grupo
  "chunk_obj" (quality nao lhes mexe), candeeiros 170 m, resto 120 m; candeeiro real ate 16k tri (o dela
  tem 13,9k) a cada 60 m; mapa redesenha 8x/s e predios so no mapa grande; sem "[transito]" na Saida;
  Auto desce para Baixa se < 12 FPS. Carro dela: `_paint_body` pinta a carrocaria de preto
  (`own_car_color`), modelo 10 cm mais baixo, sombra de contacto mais escura.

- Ronda 17 (ela: "nao da vontade de jogar, cidade vazia, stressante"): plano aceite = zona pequena e
  viva + aulas e exame. `exame_chelas.json` (tools/recortar.py chelas.json exame_chelas.json -408 -50 900:
  1,8 x 1,8 km a volta do Centro de Exames; usa o mesmo chelas_alturas.bin) e o 1.o mapa do menu.
  AULAS (menu MODES aula_rotunda/prioridade/stop/subida/faixas): route_guide `_lesson_path` (250-900 m,
  `_path_has`), `_finish_lesson` 1-3 estrelas guardadas em user://progresso.json (`load_progress`/
  `save_progress`; o menu mostra as estrelas). EXAME: `_exam_report` aprovado/reprovado (eliminatorias:
  vermelho, STOP, sentido proibido, atropelamento, "muito grave", batida; ou > 30 pontos), lista de faltas,
  `fault_marks` (cruzes vermelhas no mapa). car.gd `faults_log` [{msg, pts, pos}] em warn() com pts > 0.
  Transito 34 carros, pessoas 16. Jogo cozy: CLAUDE.md proprio enviado para a pasta dela no PC LG.

- Ronda 18 (ela quase desistiu: "parece tudo podre"; 12 FPS em Baixa = limite do Mac): ESTILO ANIME
  opcional (menu "Estilo grafico", guardado em user://estilo.txt; Engine meta "estilo_anime";
  `CarMesh.toon_on()`). city_loader `TOON_LIGHT` (light() em degraus) acrescentado aos shaders da cidade;
  StandardMaterial3D com DIFFUSE_TOON/SPECULAR_TOON + rim (`CarMesh.style_material/style_mesh/
  style_node`); ceu desenhado, cores saturadas (adjustment), Filmic. style_material tambem corrige as
  TRANSPARENCIAS falsas (alpha -> scissor, exceto vidro) - era o carro "as manchas" e os bonecos
  transparentes. Escala 3D Baixa 0.65 / Media 0.8. Ideias seguintes: preencher ruas (floreiras, toldos,
  arvores, pessoas) no mesmo estilo; contornos; personagens VRoid (VRM) se ela quiser.

- Ronda 19 (ela: "falta vontade de jogar", carro de pouca qualidade por dentro e por fora, ruas vazias;
  quer testar Gemini): objetos.gd tipos novos banco/floreira/esplanada/quiosque/bicicleta/papeleira
  (city_loader `_place_objects` a porta das lojas reais: esplanadas nos cafes, floreiras, bicicletas,
  papeleiras, quiosques raros). car.gd: interior por codigo num no `cabin`; `meu_carro_interior.glb`
  -> `own_interior` mostra o modelo tambem na camara de dentro. Guia Gemini -> Hunyuan3D/Meshy/Tripo ->
  .glb em MODELOS_LEIA-ME.md. Eu nao consigo usar o Gemini: ela gera e envia (Drive). LISTA_GEMINI.md
  (pedidos prontos: texturas A, objetos B, carros C, interior 2D D com verde #00FF00 para recortar).
  modelos_extra/ (no repositorio, CC0 Poly Haven): painted_wooden_bench, planter_box_01,
  outdoor_table_chair_set_01 (banco/floreira/esplanada aparecem ja sem ela fazer nada). Lag por resolver
  (pedidos FPS/mapa sem resposta).
- Ronda 19c: ela quer que EU gere as imagens (nao consigo fotos/Gemini). tools/texturas_codigo.py desenha
  texturas sem costuras (numpy/PIL): calcada (Voronoi) + relevo, calcada_ondas, azulejo azul/verde, telhado.
  No jogo: CALCADA_SHADER `has_albedo`/`nscale` 0.9 (calcada lisa sem ondas); predios estilo azulejo usam
  tex_azul/tex_verde (`has_azul`, 14 cm por azulejo, verde se fract(hb*3.7) > 0.55).
- Ronda 20: IMAGENS DO GEMINI dela (Drive; descarregar com gdown --skip-download para ids + curl
  drive.usercontent.google.com/download?id=..&confirm=t). tools/imagens_gemini.py: recorta verde, seamless,
  relevo pela luminancia. car.gd `_build_cockpit`/`_update_cockpit`: interior_carro.png (CanvasLayer 1) +
  volante.png (roda -steer*13, WHEEL_AT 0.31/0.86) so na camara de dentro; Q/E/B desvanece e volta o 3D
  (`cabin`); painel no ecra quando o interior em imagem esta ligado. city_loader: fachada fotografica
  (`fac_photo`, `has_fphoto`, `fphoto_size`) nos predios estilo 0 e 0.75 acima do res-do-chao; `map_lat` < 38.73
  -> pombalina (Baixa), senao anos 70 (Chelas). calcada/telhas trocadas pelas do Gemini (nscale 0.65).
  Ela tem NVIDIA build e Meshy; nao encontrou a API key da NVIDIA. Faltam do Gemini: A6 A7, B (3D), C.
  Ronda 20b: fachada_azulejo.jpg (faixa de 1 andar, 7.0 x 4.1 m) nos predios estilo 0.35 (`has_fazul`). Imagens
  dela de floreira (hjw3sh) e quiosque (qily1z) -> ela passa no Meshy (Image to 3D) -> objetos/floreira.glb,
  quiosque.glb (os dela ganham aos de modelos_extra).
- Ronda 21: Atlas (World Labs) gasta creditos por render: desaconselhado; perguntei se exporta o layout em GLB.
  Meshy so lhe restam 50 creditos -> pessoas pelo Mixamo, objetos pelo Hunyuan3D-2 (HF, gratis).
  tools/metro_paragens.py mapa.json osm_bruto.json -> data metro (exame 13, chelas 25) e bus_stops (103/320)
  (osm_bruto = scratchpad chelas/chelas_raw.json). tools/recortes.py: 7 pessoas do Gemini recortadas do fundo
  (texturas/recortes/pessoa_N.png), porta_lisboa.jpg, metro_m.png, metro_entrada.png. city_loader
  `_add_street_life`: sinal do Metro (poste + cubo de 4 QuadMesh com o M, placa ENTRADA) nas entradas reais;
  abrigos de autocarro (mesh por codigo `_box_into`, MultiMesh) nas paragens reais virados para a rua
  (`_nearest_road` pelo road_grid); pessoas recortadas = Sprite3D BILLBOARD_FIXED_Y 1,72 m nas paragens e a
  porta de 1/4 das lojas (90 m). Shader: porta (`has_porta`) em 1/3 das celulas do res-do-chao.
- FEEDBACK APOS RONDA 21 (capturas): 3-6 FPS mesmo em Baixa; ruas parecem 'papel' (planas, separadores
  de calcada no meio da estrada, sem relevo); predios repetitivos com grandes paredes cinzentas lisas; poucos
  sinais; carro dela com manchas pretas (`_paint_body` pinta so partes) ; carros antigos por codigo continuam;
  interior em imagem: espelhos da imagem nao refletem (os SubViewports antigos aparecem a parte), volante 2D
  e sem ver a mudanca. Ela disse que o projeto nao esta alinhado com o que imagina e parou. Nao insistir;
  se voltar: escopo pequeno e feito a mao (ex. um parque/percurso curto) ou outros jogos (C:\SOFIA, Sessao).

- NOVA DIRECAO (nov 2026): ela pediu uma versao "2D mas nao completamente" e escolheu o estilo C
  (vista de cima inclinada, LOW-POLY COLORIDO, tipo Art of Rally). Feita em HTML/three.js r128 num ficheiro
  unico (`versao_25d/conduzpt_25d.html`, ~750 KB, three embutido) - EU consigo testar com Playwright (swiftshader).
  Dados reais da zona do exame (raio 400 m do Centro de Exames): ruas com passeios/lancis/marcas/zebras,
  predios extrudidos com janelas (textura canvas) e telhados de 4 aguas, relevo LiDAR, 23 semaforos com 2 fases,
  peoes nas passadeiras, 18 carros de transito, paragens, Metro, arvores. Regras: vermelho, velocidade, passeio,
  sentido proibido, atropelamento, nao ceder ao peao, batidas; missao = chegar ao Centro de Exames (seta),
  relatorio aprovada/reprovada. Cores sem conversao (LinearEncoding, sem tone mapping) para ficarem saturadas.
  Ela NAO gostou do low-poly: quer REALISTA 'tipo Civilization VII mas nao so vista de cima' -> versao_25d/
  conduzpt_realista.html (~14 MB): MeshStandard com texturas (asfalto PH, calcada/fachadas anos70+azulejo/telhas
  do Gemini, relva PH), ceu em degrade de fim de tarde, sol baixo, base das paredes escurecida (4 m), copas
  suaves com textura, carro dela = Daihatsu Ayla GLB (frente certa com CAR_FLIP=false), transito SUV/utilitario
  GLB, pessoas = recortes do Gemini (planos virados para a camara), camaras maquete/atras/perto + zoom.
  Ela: 'predios com imagens parecem papel' + mandou imagens do Civilization VI/VII (denso, quente, relevo marcado).
  -> predios3d.js (inserido no jogo_real.js): predios em 3D de verdade estilo Chelas 60-80: reboco PH tingido,
  janelas recuadas (ombreiras, vidro, estore, caixilho, peitoril), varandas (laje + guarda = painel com textura de
  barras alphaTest) ou marquises, roupa, vasos, parabolicas, AC, montras com letreiro/toldo, porta com pala,
  cornija, platibanda, casa das maquinas; casas < 9 m com telhado de 4 aguas com beiral. Blocos de 120 m e LOD
  (perto < 200 m: detalhe ~410k tri; longe: parede com janelas desenhadas). shadowSide DoubleSide nas paredes/vidro.
  Proximo pedido possivel: mais densidade (arbustos, campos), cores mais quentes, relevo exagerado.

- **JOGO3D (dez 2026, versao ATUAL, substitui versao_25d)**: `jogo3d/ConduzPT.html` (~30 MB, 1 ficheiro, abre com duplo clique, sem rede).
  Codigo em `jogo3d/src/` (1_base, 2_mundo, 3_edificios, 4_carro, 5_vida, 6_jogo, pagina.html), assets em `jogo3d/assets/`, ferramentas em
  `jogo3d/tools/`. Reconstruir: `cd jogo3d && python3 tools/construir.py assets assets/three ConduzPT.html assets/fundo.webp`. three.js r128
  (InstancedMesh.setColorAt ANTES de count = 0). Duas zonas (exame.bin, baixa.bin, feitas por tools/mapa.py a partir dos .json + LiDAR); modos
  exame/aula/livre; camaras condutor/atras/maquete/cima. Carro dela: tools/carro.py (Ayla + tablier novo; o corte do forro da porta usa raycast
  para nao furar a chapa). Feitos a mao: Arco da Rua Augusta, arcadas do Terreiro do Paco, portico do D. Maria II. Testes: `?teste&percurso=N&q=baixa`
  e `passo(1/30)` no Playwright. NAO exato: fachadas sao do estilo da zona, nao copia de cada predio (faltam fotos). FPS no Mac dela por medir (tecla I).
  Ideias: ortofotos DGT 25 cm (folhas 431-1 a 431-4, login na CDD) para o chao; mais monumentos (Se, Santa Justa, Carmo).

- **JOGO3D ronda de 24 dez 2026** (entregue `ConduzPT-centro-lisboa.html`, 57 MB, ficheiro novo ao lado do antigo; NAO esta no repositorio, reconstroi-se com
  `cd jogo3d && python3 tools/construir.py assets assets/three saida.html assets/fundo.webp`). Base = lojas-reais (handoff "Vesper": nao remover nada, corrigir o
  sistema todo, capturas antes/depois, nome novo por versao). Baixa -> Centro de Lisboa (3,4 x 2,6 km: Marques, Avenida, Rato, Santos, Alfama, Tejo, Ponte 25 de Abril e
  Cristo Rei ao longe). Fazer um mapa: `alarga.py`/`osm_to_json.py --origem` -> `rio.py` (rio pela linha de costa) -> `mapa.py` -> `lojas_tipo.py` (tipo real da loja no OSM)
  -> `luz.py` -> `longe.py`. Interiores das lojas: `lojas.py` (Blender). Aprendido: (1) sortear pessoas/carros so em `arcosPerto`; (2) `altura()` longe do jogador nao abre
  blocos (eletricos longe faziam 25 ms por passo, agora 1,7); (3) superficies asperas sem brilho especular (contra o sol ficava tudo branco); (4) distancias > 125 m
  da borda tem barreira de obras. Conducao: `Math.atan(lerp(5.4,3.2)...)` limita a direcao pela velocidade. Por confirmar com ela: FPS (tecla I) e sensacao da conducao.
  Antes de publicar: trocar a carrinha (modelo de jogo comercial). Paredes alegres mudaram de cor em alguns predios (sorteio novo).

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
- `lisboa.json` NOVO (export.json que ela carregou em `main`, convertido com
  `--bbox 38.7040,-9.1480,38.7180,-9.1270`): 1.8 x 1.5 km (Baixa, Chiado, Rossio, Restauradores,
  Martim Moniz, Alfama, Cais do Sodre, Tejo), 962 ruas, 5173 edificios, 127 semaforos,
  349 passadeiras, 1356 arvores, 61 lugares, 58 monumentos (coluna, estatua grande/pequena,
  busto, chafariz; placas ignoradas). Relevo real: 0-96 m (Castelo).
- Mapa maior = mais pesado: grelhas espaciais para candeeiros/passadeiras, mini-mapa so desenha
  ruas perto, placas de nome no maximo 1 por rua a cada 120 m.
- Transito corrigido (era `sync_to_physics = true` no AnimatableBody3D, que prendia os carros
  na origem). `traffic.gd` ainda escreve diagnostico "[transito] ..." de 3 em 3 s.
- Ela confirmou que o mapa real funciona mas estava LENTO ("legado"): esta ronda dividiu a cidade
  em blocos e criou quality.gd. Carro novo, eletricos e graficos novos ainda nao confirmados.
- Referencia visual pedida: American Truck Simulator / BeamNG (dentro do possivel numa UHD 617).
- Correr o Godot aqui (binario descarregado) foi bloqueado pelas regras da sessao: nao insistir.
- Objetivo do jogo (opiniao do Reddit): ATS/BeamNG nao fazem cumprir regras; o ConduzPT deve
  ser o simulador que faz cumprir o Codigo da Estrada em ruas reais (multas, pontos).
- Voz do instrutor: so funciona se o macOS tiver voz portuguesa instalada (ela nao tem espaco).

- `chelas.json` FEITO (3,5 x 3,5 km: Chelas, Olivais, Marvila, Bela Vista, Expo; 3197 ruas, 3751
  edificios, 249 semaforos, 1072 passadeiras, 78 STOP/cedencia, 100 troços de rotunda, Tejo;
  escolas: "Escola de Conducao da Bela Vista" e "Escola de Conducao Seguranca Maxima Expo";
  Continente, Lidl, Pingo Doce). Os servidores Overpass nao funcionaram (nem para ela no browser):
  usar a API oficial (api.openstreetmap.org, permitida no ambiente) em bocados de 0.008 x 0.0064
  graus, juntar com `tools/juntar_osm.py` e converter com
  `--bbox 38.7380,-9.1300,38.7700,-9.0900`. Centro de exames do IMT nao aparece no OSM.
- Ela pensou em mudar para Unity/Unreal; recomendei ficar no Godot (o limite e a arte e o Mac).
- Ela tem um PC fixo (placa desconhecida). Plano: copiar o projeto para la, mudar o renderizador
  para Forward+; quality.gd deteta-o e acrescenta o nivel "Ultra" (SDFGI, SSAO, SSR, nevoeiro
  volumetrico, TAA). Centro de exames: R. Andre Vidal de Negreiros 30B, posto por
  `tools/lugares_extra.json` (meio da rua, nao ha numeros de porta no OSM).
- Visao de futuro dela: modo aprender, missoes tipo GTA (gasolina, inscrever na escola, ir buscar
  alguem), online, objetos com fisica (bater e reagir).
- Ela quer realismo "como os olhos": pessoas realistas e maos exigem modelos (Mixamo/Sketchfab).

## Proximos passos (ideias, por ordem)
2. Percursos fixos com nome (ex.: Rossio -> Praca do Comercio): exige descarregar area maior
   no Overpass e atribuir coordenadas.
3. Prioridades nos cruzamentos (ceder a direita), peoes nas passadeiras, eletricos.
4. Arte com licenca livre: maos/bracos (Mixamo, conta Adobe gratis) e interior/carro (Sketchfab
   CC-BY) em .glb, que ela tem de descarregar (login). Mais texturas Poly Haven (fachadas, calcada).

## Outros projetos (fora do ConduzPT)
- Game jams, ideias de jogos (Sessao, Vies...), prototipos HTML e conselhos estao numa pasta SEPARADA
  "Ideias_e_Jams" (com o seu proprio CLAUDE.md), entregue a ela em ZIP. O jogo cozy tem a sua pasta no PC LG.
  Nao misturar com este repositorio.
