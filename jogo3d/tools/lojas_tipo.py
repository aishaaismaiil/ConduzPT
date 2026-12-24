"""Da a cada loja do mapa ja feito (.bin) o tipo verdadeiro que esta no OpenStreetMap.
    python3 lojas_tipo.py mapa.bin 'osm/*.osm'"""
import sys, json, zlib, glob, collections, xml.etree.ElementTree as ET
T = {'clothes': 'roupa|moda', 'shoes': 'roupa|sapataria', 'boutique': 'roupa|moda', 'fashion_accessories': 'roupa|acessórios', 'bag': 'roupa|malas', 'fabric': 'roupa|tecidos', 'tailor': 'roupa|alfaiate', 'sports': 'roupa|desporto', 'leather': 'roupa|peles', 'second_hand': 'roupa|segunda mão', 'laundry': 'clinica|lavandaria', 'dry_cleaning': 'clinica|lavandaria',
     'jewelry': 'joalharia|ourivesaria', 'watches': 'joalharia|relojoaria', 'books': 'livros|livraria', 'stationery': 'livros|papelaria', 'newsagent': 'livros|jornais', 'copyshop': 'livros|cópias', 'music': 'livros|música', 'antiques': 'generica|antiguidades', 'art': 'generica|galeria', 'craft': 'generica|artesanato', 'gift': 'generica|lembranças', 'souvenir': 'generica|lembranças', 'ceramics': 'generica|cerâmica', 'pottery': 'generica|cerâmica', 'interior_decoration': 'generica|decoração', 'furniture': 'generica|móveis', 'houseware': 'generica|casa', 'florist': 'supermercado|florista', 'toys': 'generica|brinquedos', 'variety_store': 'generica|loja', 'hardware': 'generica|ferragens', 'doityourself': 'generica|ferragens', 'tobacco': 'livros|tabacaria',
     'electronics': 'eletronica|eletrónica', 'mobile_phone': 'eletronica|telemóveis', 'computer': 'eletronica|informática', 'optician': 'clinica|óptica', 'camera': 'eletronica|fotografia', 'photo': 'eletronica|fotografia', 'hairdresser': 'clinica|cabeleireiro', 'beauty': 'clinica|estética', 'massage': 'clinica|massagens', 'tattoo': 'clinica|tatuagens', 'cosmetics': 'farmacia|cosmética', 'perfumery': 'farmacia|perfumaria', 'chemist': 'farmacia|drogaria', 'herbalist': 'farmacia|ervanária', 'travel_agency': 'banco|viagens', 'estate_agent': 'banco|imobiliária', 'car': 'banco|automóveis', 'ticket': 'banco|bilhetes',
     'convenience': 'supermercado|minimercado', 'supermarket': 'supermercado|supermercado', 'greengrocer': 'supermercado|frutaria', 'butcher': 'supermercado|talho', 'seafood': 'supermercado|peixaria', 'deli': 'supermercado|mercearia', 'wine': 'restaurante|garrafeira', 'alcohol': 'restaurante|garrafeira', 'bakery': 'cafe|padaria', 'pastry': 'cafe|pastelaria', 'confectionery': 'cafe|doçaria', 'chocolate': 'cafe|chocolates', 'coffee': 'cafe|cafés', 'tea': 'cafe|chás', 'ice_cream': 'cafe|gelados'}
R = {}
for f in glob.glob(sys.argv[2]):
    for e in ET.parse(f).getroot():
        t = {x.get('k'): x.get('v') for x in e.findall('tag')}; n = t.get('name'); s = t.get('shop')
        if n and s and s.split(';')[0] in T: R[n] = T[s.split(';')[0]]
        elif n and t.get('amenity') == 'ice_cream': R[n] = T['ice_cream']
z = json.loads(zlib.decompress(open(sys.argv[1], 'rb').read())); c = collections.Counter(); nn = collections.Counter()
for b in z['ed']:
    for l in b.get('lj', []):
        k = R.get(l[2]) or R.get(l[2].strip())
        if k and l[3] in ('loja', 'supermercado', 'pastelaria') or k and '|' in l[3]: l[3] = k
        elif l[3] == 'loja': l[3] = 'generica|'
        c[l[3]] += 1
print(c.most_common(30)); open(sys.argv[1], 'wb').write(zlib.compress(json.dumps(z, separators=(',', ':'), ensure_ascii=False).encode(), 9))
