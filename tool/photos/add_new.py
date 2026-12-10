"""Add boutique / ferreteria / tecnologia to the graded photo set.

Same pipeline as process_all.py, run separately so the original 17 photos
stay untouched. Raw sources already sit in raw/<name>.jpg.
"""
from PIL import Image
from grade import crop, grade, export

R = {'4x3': 4 / 3, '1x1': 1.0}

# name: (unsplash id, author, username, subject, {ratio: (cx, cy, zoom)})
P = {
    'boutique': (
        'O8lxsc1RwCQ', 'Tyler Davis', 'tymotion',
        "Ropa colgada en una boutique",
        {'4x3': (0.5, 0.42, 1.05), '1x1': (0.5, 0.42, 1.35)},
    ),
    'ferreteria': (
        'VrF2AnqWZlo', 'Jakub Żerdzicki', 'jakubzerdzicki',
        'Herramientas colgadas en pared de taller',
        {'4x3': (0.5, 0.42, 1.0), '1x1': (0.55, 0.4, 1.15)},
    ),
    'tecnologia': (
        'X0WPyJzlMpk', 'appshunter.io', 'appshunter',
        'Celulares exhibidos en una tienda',
        {'4x3': (0.5, 0.55, 1.05), '1x1': (0.5, 0.55, 1.35)},
    ),
}

for i, (name, (uid, author, user, subject, crops)) in enumerate(P.items()):
    src = Image.open(f'raw/{name}.jpg').convert('RGB')
    for r, (cx, cy, z) in crops.items():
        out_path = f'../../assets/photos/{name}_{r}.webp'
        export(grade(crop(src, R[r], cx, cy, z), seed=i + 100), out_path,
               max_side=600 if r == '1x1' else 1200)
        print('wrote', out_path)
