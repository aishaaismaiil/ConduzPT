# ConduzPT (prototipo, privado)

Prototipo em Godot 4.4 (renderer Compatibility).

## Ficheiros (todos na raiz do projeto Godot, em `res://`)
- `city_loader.gd` - le o JSON e constroi a cidade (ruas, passeios, edificios, arvores, ceu) e cria o carro e o instrutor. Vai no no raiz (Node3D) da cena.
- `car.gd` - carro (motor, mudancas, embraiagem, piscas, cinto, camara do condutor, espelho). Criado por codigo. Tecla H mostra todas as teclas.
- `route_guide.gd` - instrutor: percurso, instrucoes, mini-mapa, pontos.
- `traffic.gd` - transito.
- `traffic_lights.gd` - semaforos, STOP e multas.
- `car_mesh.gd` - modelos 3D feitos por codigo (carros, rodas, eletrico).
- `trams.gd` - eletricos a circular.
- `quality.gd` - qualidade dos graficos (tecla F).
- `minimap.gd` - mini-mapa.
- `street_signs.gd` - placas com os nomes das ruas e sinais de transito.
- `fly_camera.gd` - camara livre (quando `Drive Mode` esta desligado).
- `cidade.tscn` - cena principal (no raiz Node3D com `city_loader.gd`, `Json Path = res://lisboa.json`).
- `exemplo.json` - cidade minima para testar.

## Dados de Lisboa
1. Correr a pergunta de `tools/overpass_lisboa.txt` no Overpass (overpass-turbo.eu ou a API) e guardar o JSON.
2. `python3 tools/osm_to_json.py dados.json lisboa.json --bbox 38.7040,-9.1480,38.7180,-9.1270` (precisa de `pip install shapely`)
3. Pôr `lisboa.json` em `res://` e `Json Path = res://lisboa.json` no no raiz.

Dados (c) OpenStreetMap contributors (ODbL). Manter a atribuicao.
