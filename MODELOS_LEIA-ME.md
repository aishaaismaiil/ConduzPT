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
