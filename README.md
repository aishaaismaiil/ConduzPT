# ConduzPT (prototipo, privado)

Prototipo em Godot 4.4 (renderer Compatibility).

## Ficheiros (todos na raiz do projeto Godot, em `res://`)
- `city_loader.gd` - le o JSON e constroi a cidade (ruas, passeios, edificios, arvores, ceu) e cria o carro e o instrutor. Vai no no raiz (Node3D) da cena.
- `car.gd` - carro (colisoes, camara). Criado por codigo.
- `route_guide.gd` - instrutor: percurso, instrucoes, mini-mapa, pontos.
- `traffic.gd` - transito.
- `minimap.gd` - mini-mapa.
- `fly_camera.gd` - camara livre (quando `Drive Mode` esta desligado).
- `cidade.tscn` - cena principal (no raiz Node3D com `city_loader.gd`, `Json Path = res://lisboa.json`).
- `exemplo.json` - cidade minima para testar.

## Dados de Lisboa
1. overpass-turbo.eu: exportar "dados brutos OSM" da zona (ruas `highway` e `building`).
2. `python3 tools/osm_to_json.py lisboa.osm lisboa.json`
3. Pôr `lisboa.json` em `res://` e `Json Path = res://lisboa.json` no no raiz.

Dados (c) OpenStreetMap contributors (ODbL). Manter a atribuicao.
