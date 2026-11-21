# ConduzPT 2.5D (versao low-poly no browser)

Abre `conduzpt_25d.html` com duplo clique (Chrome/Safari). Nao precisa de Godot nem de internet.

Para o Claude (refazer o ficheiro unico):
1. `python3 tools/demo25d_dados.py exame_chelas.json chelas_alturas.bin -408 -50 400 versao_25d/mapa.js`
2. three.js r128 (`three.min.js`, do npm: registry.npmjs.org/three/-/three-0.128.0.tgz) em
   `versao_25d/three_dl/package/build/three.min.js` (nao esta no repositorio)
3. `python3 versao_25d/juntar.py versao_25d/conduzpt_25d.html` e testar com `node versao_25d/teste.js <html> <pasta>`

## Versao REALISTA (estilo maquete, tipo Civilization) - `conduzpt_realista.html`
Fontes: `jogo_real.js` + `modelo_real.html`; `python3 versao_25d/juntar_real.py <saida.html>` embute three.js,
GLTFLoader (three_dl/package/examples/js/loaders), texturas de `assets/*.jpg` + pessoas `assets/pessoa_*.png`
(copiar de texturas/recortes) e carros `assets/*.glb` (Daihatsu Ayla = o teu carro, SUV e utilitario no transito;
texturas reduzidas com trimesh). Camaras: maquete / atras / perto (C) + roda do rato.
`CAR_FLIP`/`SUV_FLIP`/`UTIL_FLIP` no topo do jogo_real.js se algum carro andar ao contrario.
