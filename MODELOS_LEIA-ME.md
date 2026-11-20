# Modelos 3D (carros, pessoas, objetos)

As pastas `carros`, `pessoas` e `objetos` ficam SO no teu Mac, dentro da pasta do projeto Godot.
Nao vem no ZIP do GitHub (assim nunca sao apagadas quando atualizas).

## carros
Poe aqui modelos 3D de carros reais (.glb de preferencia) para o transito.
Onde: sketchfab.com -> pesquisar (ex.: "Renault Clio", "Peugeot 208", "Fiat 500", "taxi")
-> filtros: "Downloadable" e licenca "CC Attribution" (ou CC0) -> modelos com menos de 100 mil
triangulos (o Mac e fraco) -> Download -> formato "GLB".
Se um carro aparecer virado ao contrario, acrescenta "inverter" ao nome do ficheiro
(ex.: clio_inverter.glb).
Licenca CC Attribution: escreve aqui o nome do autor de cada modelo, para os creditos.

## pessoas
Poe aqui modelos 3D de pessoas (.fbx ou .glb) com animacao de andar.
O jogo usa todos os que estiverem nesta pasta e mete-os a andar nos passeios.

Caminho gratuito:
1. MakeHuman (makehumancommunity.org): criar a pessoa e moldar cara/corpo; exportar .fbx
2. Mixamo (mixamo.com, conta Adobe gratis): carregar o .fbx, escolher a animacao "Walking"
   com a opcao "In Place" ligada, descarregar em FBX ("With Skin").
3. Copiar o .fbx para esta pasta.
(Tambem se podem usar as personagens prontas do proprio Mixamo.)

## objetos
Trotinete, mota (motorcycle), caixote do lixo (trash), marco do correio (mail), candeeiro (streetlamp),
semaforo de peoes (pedestrian_traffic_light), tampa de esgoto (manhole), chafariz (fountain).
O jogo reconhece-os pelo nome do ficheiro (.glb).
Novos tipos (ronda 19): banco (bench), floreira (planter/vaso), esplanada (mesa com cadeiras: cafe_table),
quiosque (kiosk), bicicleta (bicycle), papeleira (litter). O nome do ficheiro tem de conter a palavra,
ex.: floreira.glb, esplanada.glb, quiosque.glb. Se aparecer virado ao contrario, junta "inverter" ao nome.

## Fazer objetos com IA (Gemini -> 3D -> jogo)
1. Gemini (gemini.google.com): pedir UMA imagem do objeto sozinho, fundo branco liso, vista de 3/4,
   sem sombras nem texto. Ex.: "Uma floreira de rua de Lisboa em pedra clara com flores vermelhas,
   objeto isolado, fundo branco liso, vista de tres quartos, estilo realista, sem texto".
   Descarregar a imagem.
2. Imagem -> 3D num destes sites (todos tem plano gratis): Hunyuan3D (3d.hunyuan.tencent.com),
   Meshy (meshy.ai), Tripo (tripo3d.ai). Carregar a imagem -> "Image to 3D" -> esperar ->
   descarregar em GLB. Se o site perguntar o numero de poligonos/faces, escolher BAIXO
   (ate ~10 mil para objetos pequenos).
3. Mudar o nome do ficheiro (ex.: floreira.glb) e po-lo na pasta objetos. Abrir o jogo: na Saida aparece
   "Objetos reais: [...]". Se disser que e pesado demais, gerar de novo com menos poligonos.
4. Ler as regras de cada site: o que podes fazer com os modelos (uso em jogos, creditos).

## Interior do teu carro
Se o teu carro (carros/meu_carro...) tiver bancos, tablier e volante por dentro, chama-lhe
meu_carro_interior.glb: na camara de dentro (tecla C) passas a ver o interior do modelo em vez do
tablier feito por codigo. Se ficar estranho, tira "interior" do nome e volta tudo ao que era.
(Interiores feitos por IA a partir de uma imagem quase nunca ficam bons; para isto e melhor um carro
do Sketchfab que diga "interior" na descricao.)
