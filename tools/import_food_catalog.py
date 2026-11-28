"""USDA SR Legacy CSV arşivinden kaynak kimlikleri korunmuş Türkçe seçki üretir."""
import argparse
import csv
import hashlib
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CATEGORIES = {
    '1': 'Süt ürünleri ve yumurta', '2': 'Baharatlar', '4': 'Yağlar',
    '5': 'Tavuk ve hindi', '9': 'Meyveler', '11': 'Sebzeler',
    '12': 'Kuruyemiş ve tohumlar', '13': 'Etler', '14': 'İçecekler',
    '15': 'Balık ve deniz ürünleri', '16': 'Baklagiller', '17': 'Etler',
    '18': 'Ekmek ve unlu ürünler', '19': 'Diğer', '20': 'Tahıllar ve makarna',
}
QUALIFIERS = [
    (r'hard-boiled', 'haşlanmış'), (r'soft-boiled', 'rafadan'),
    (r'fried', 'kızartılmış'), (r'scrambled', 'karıştırılarak pişirilmiş'),
    (r'poached', 'suda kabuksuz pişirilmiş'), (r'boiled', 'haşlanmış'),
    (r'roasted', 'fırınlanmış/kavrulmuş'), (r'baked', 'fırında pişmiş'),
    (r'grilled', 'ızgara'), (r'steamed', 'buharda pişmiş'),
    (r'stewed', 'sulu pişmiş'), (r'braised', 'az suda pişmiş'),
    (r'raw', 'çiğ'), (r'canned', 'konserve'), (r'frozen', 'dondurulmuş'),
    (r'dried|dehydrated', 'kurutulmuş'), (r'drained', 'süzülmüş'),
    (r'without salt|unsalted|no salt', 'tuzsuz'),
    (r'with salt|salt added|salted', 'tuz eklenmiş'),
    (r'in oil', 'yağ içinde'), (r'in water', 'suda'),
    (r'nonfat|fat free|fat-free|skim milk', 'yağsız'), (r'lowfat|low-fat|low fat', 'az yağlı'),
    (r'reduced fat', 'yağı azaltılmış'), (r'whole milk', 'tam yağlı sütten'),
    (r'with skin|with peel', 'kabuklu/derili'), (r'without skin|without peel|peeled', 'kabuksuz/derisiz'),
    (r'unsweetened|no added sugar', 'şeker eklenmemiş'),
    (r'with added sugar|sweetened', 'şeker eklenmiş'),
    (r'2% (milkfat|fat)', 'yüzde 2 yağlı'), (r'1% (milkfat|fat)', 'yüzde 1 yağlı'),
    (r'dry heat', 'kuru ısıyla pişmiş'), (r'enriched', 'zenginleştirilmiş'),
    (r'unenriched', 'zenginleştirilmemiş'), (r'juice', 'suyu'),
    (r'paste', 'ezme'), (r'puree', 'püre'), (r'powder', 'toz'),
    (r'sliced', 'dilimli'), (r'chopped', 'doğranmış'),
    (r'sprouted', 'filizlenmiş'), (r'honey roasted', 'ballı kavrulmuş'),
    (r'heavy syrup', 'yoğun şurupta'), (r'light syrup', 'hafif şurupta'),
    (r'in syrup', 'şurupta'), (r'red', 'kırmızı'), (r'yellow', 'sarı'),
    (r'green', 'yeşil'), (r'whole', 'bütün'),
]


def rows(directory, name):
    with (directory / (name + '.csv')).open(encoding='utf-8-sig', newline='') as stream:
        yield from csv.DictReader(stream)


def import_catalog(directory, archive):
    prefixes = list(csv.DictReader((ROOT / 'tools/food_names.tsv').open(encoding='utf-8'), delimiter='\t'))
    priority_rows = list(csv.DictReader((ROOT / 'tools/food_priority.tsv').open(encoding='utf-8'), delimiter='\t'))
    priority_names = {row['fdc_id']: row['name'] for row in priority_rows}
    priority_foods = []
    groups = [[] for _ in prefixes]
    for food in rows(directory, 'food'):
        if food['fdc_id'] in priority_names:
            priority_foods.append({**food, 'name': priority_names[food['fdc_id']]})
        if food['food_category_id'] not in CATEGORIES:
            continue
        description = food['description']
        if re.search(r'Pillsbury|KELLOGG|CAMPBELL|McDONALD|KFC|babyfood|infant|toddler|gerber|restaurant|fast food', description, re.I):
            continue
        for index, prefix in enumerate(prefixes):
            match = re.match(prefix['pattern'], description, re.I)
            if not match:
                continue
            detail = description[match.end():].lower()
            labels = []
            for pattern, label in QUALIFIERS:
                if re.search(r'\b(?:' + pattern + r')\b', detail) and label not in labels:
                    if label == 'tuz eklenmiş' and 'tuzsuz' in labels:
                        continue
                    if label == 'şeker eklenmiş' and 'şeker eklenmemiş' in labels:
                        continue
                    if label == 'zenginleştirilmiş' and 'unenriched' in detail:
                        continue
                    labels.append(label)
            if 'cooked' in detail and not any(word in detail for word in ['boiled', 'roast', 'baked', 'grilled', 'steamed', 'stewed', 'braised', 'fried', 'scrambled', 'poached', 'dry heat']):
                labels.insert(0, 'pişmiş')
            if 'cooked' in detail and 'çiğ' in labels:
                labels.remove('çiğ')
            if 'dry' in detail and not any(word in detail for word in ['dried', 'dry heat', 'roasted']):
                labels.append('kuru')
            name = prefix['name'] + (', ' + ', '.join(labels) if labels else '')
            # Aynı kısa ad altında farklı kaynak çeşitleri gizlenmez; seçkide biri tutulur.
            groups[index].append({**food, 'name': name})
            break
    order = {row['fdc_id']: index for index, row in enumerate(priority_rows)}
    priority_foods.sort(key=lambda food: order[food['fdc_id']])
    selected, names = list(priority_foods), {food['name'] for food in priority_foods}
    used_ids = {food['fdc_id'] for food in priority_foods}
    for group in groups:
        group.sort(key=lambda food: ('raw' not in food['description'].lower(), 'cooked' not in food['description'].lower(), int(food['fdc_id'])))
    for position in range(max(map(len, groups))):
        for group in groups:
            if len(group) <= position or group[position]['name'] in names or group[position]['fdc_id'] in used_ids:
                continue
            food = group[position]
            selected.append(food)
            names.add(food['name'])
            used_ids.add(food['fdc_id'])
    identifiers = {food['fdc_id'] for food in selected}
    nutrient_fields = {'1008': 'kcal', '1003': 'protein_g', '1005': 'carbohydrate_g', '1004': 'fat_g', '1079': 'fiber_g'}
    nutrients = {identifier: {field: None for field in nutrient_fields.values()} for identifier in identifiers}
    for row in rows(directory, 'food_nutrient'):
        if row['fdc_id'] in identifiers and row['nutrient_id'] in nutrient_fields and row['amount'] != '':
            nutrients[row['fdc_id']][nutrient_fields[row['nutrient_id']]] = float(row['amount'])
    selected = [food for food in selected if all(nutrients[food['fdc_id']][key] is not None for key in ['kcal', 'protein_g', 'carbohydrate_g', 'fat_g'])]
    # Önce sık kullanılan temel gıdaların aynı kaynak satırları öne alınır.
    selected = selected[:500]
    if len(selected) != 500:
        raise ValueError(f'500 ayrı kaynak kaydı gerekiyor; bulunan: {len(selected)}')
    selected_ids = {food['fdc_id'] for food in selected}
    portions = {identifier: [] for identifier in selected_ids}
    for row in rows(directory, 'food_portion'):
        if row['fdc_id'] not in selected_ids or not row['gram_weight'] or not row['amount']:
            continue
        modifier = row['modifier'].strip()
        if modifier in {'large', 'medium', 'small', 'slice', 'tbsp', 'tsp', 'cup', 'oz', 'tablespoon', 'teaspoon'}:
            label = {'large': 'büyük boy adet', 'medium': 'orta boy adet', 'small': 'küçük boy adet', 'slice': 'dilim', 'tbsp': 'yemek kaşığı', 'tablespoon': 'yemek kaşığı', 'tsp': 'çay kaşığı', 'teaspoon': 'çay kaşığı', 'cup': 'US cup', 'oz': 'ons'}[modifier]
            portions[row['fdc_id']].append({'label': label, 'grams': round(float(row['gram_weight']) / float(row['amount']), 3), 'source_portion_id': row['id']})
    catalog = []
    for food in selected:
        identifier = food['fdc_id']
        catalog.append({'id': 'usda-' + identifier, 'name': food['name'],
            'category': CATEGORIES[food['food_category_id']], 'basis_grams': 100,
            'nutrients': nutrients[identifier], 'portions': portions[identifier],
            'source_kind': 'usda', 'source_id': identifier,
            'source_description': food['description'], 'source_url': f'https://fdc.nal.usda.gov/food-details/{identifier}/nutrients',
            'source_version': 'USDA SR Legacy April 2018 / FDC 2019-04-01',
            'license': 'CC0-1.0', 'recipe': '', 'carbohydrate_basis': 'USDA total carbohydrate (includes fibre)'})
    return {'version': 'usda-sr-legacy-tr-500-v1', 'count': len(catalog),
        'source': 'U.S. Department of Agriculture, Agricultural Research Service. FoodData Central, SR Legacy.',
        'download_url': 'https://fdc.nal.usda.gov/fdc-datasets/FoodData_Central_sr_legacy_food_csv_2018-04.zip',
        'archive_sha256': hashlib.sha256(archive.read_bytes()).hexdigest(),
        'note': 'Türkçe adlar arama kolaylığı içindir. ABD referans gıdalarıdır; Türkiye ürün analizi veya TürKomp verisi değildir. Asıl gıda tanımı ve çiğ/pişmiş durumu kaynak açıklamasında korunur. Değerler 100 g yenebilir kısım içindir. Lif bilinmiyorsa null kalır.',
        'foods': catalog}


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('directory', type=Path)
    parser.add_argument('archive', type=Path)
    args = parser.parse_args()
    catalog = import_catalog(args.directory, args.archive)
    target = ROOT / 'services/api/eftr/data/foods_tr_500.json'
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_text(json.dumps(catalog, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    print(json.dumps({'count': catalog['count'], 'categories': sorted({food['category'] for food in catalog['foods']})}, ensure_ascii=False))
