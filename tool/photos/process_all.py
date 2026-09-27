import subprocess, os, json
from concurrent.futures import ThreadPoolExecutor
from PIL import Image
from grade import crop, grade, export
R = {'4x3': 4/3, '1x1': 1.0, '16x9': 16/9}
# name: (unsplash id, path, author, username, subject, {ratio: (cx, cy, zoom)})
P = {
 'burger':     ('6XmQV6GccYU','photo-1572448862527-d3c904757de6','sina piryae','sinapiryae','Hamburguesa doble con queso', {'4x3':(0.50,0.62,1.15),'1x1':(0.50,0.60,1.25),'16x9':(0.50,0.60,1.0)}),
 'pizza':      ('wRw1MugFisQ','photo-1669717879542-65eb286d1b23','amin ramezani','aminrmzni','Pizza con queso fundido', {'4x3':(0.5,0.5,1.0),'1x1':(0.5,0.5,1.0),'16x9':(0.5,0.45,1.0)}),
 'fries':      ('W10EFJvbu4c','photo-1665117861973-fffa50c1afec','Wahid Sadiq','wahid_sadiq','Papas fritas en canasta', {'4x3':(0.6,0.5,1.1),'1x1':(0.62,0.5,1.2)}),
 'lemonade':   ('Ic08Jw3XysQ','photo-1695490454828-f8df9109da43','Mohammad Abbasi','mohammad_abbasi','Limonada con hierbabuena', {'4x3':(0.5,0.58,1.0),'1x1':(0.5,0.6,1.0)}),
 'wings':      ('gE28aTnlqJA','photo-1567620832903-9fc6debc209f','Chad Montano','briewilly','Alitas BBQ', {'4x3':(0.5,0.5,1.0),'1x1':(0.45,0.5,1.0)}),
 'coffee':     ('F0XGFD9Z1Uk','photo-1759259639356-7c6e74eed1ec','Nadia Valko','nadiavalko','Café pasado en filtro', {'4x3':(0.44,0.52,1.18),'1x1':(0.48,0.55,1.25)}),
 'croissant':  ('m9pzwmxm2rk','photo-1555507036-ab1f4038808a','Mae Mu','picoftasty','Croissant', {'4x3':(0.6,0.6,1.2),'1x1':(0.6,0.62,1.4)}),
 'chicken':    ('hsoJOlqsBeU','photo-1712579733874-c3a79f0f9d12','Sven Lippmann','sven_lippmann','Pollo a la brasa', {'4x3':(0.5,0.5,1.0),'1x1':(0.45,0.5,1.0),'16x9':(0.5,0.5,1.0)}),
 'pills':      ('IyBoSN9dPhY','photo-1715868655465-2276c4f93f1b','Ksenia Pixelesse','pixelesse','Blíster de tabletas', {'4x3':(0.5,0.5,1.0),'1x1':(0.5,0.5,1.0)}),
 'sanitizer':  ('WIYtZU3PxsI','photo-1583947582886-f40ec95dd752','Kelly Sikkema','kellysikkema','Alcohol en gel', {'4x3':(0.5,0.5,1.0),'1x1':(0.55,0.5,1.1)}),
 'rice':       ('-ViJiQk0vBg','photo-1645331465778-eb409d112198','Adrian Gomez','eidriang','Saco de arroz', {'4x3':(0.5,0.45,1.0),'1x1':(0.5,0.45,1.0)}),
 'bread':      ('j1gr2w10EtQ','photo-1511629036492-6c07153d3e83','Jonathan Pielmayer','jonathanpielmayer','Pan artesanal', {'4x3':(0.5,0.6,1.1),'1x1':(0.5,0.62,1.3)}),
 'dogfood':    ('0yLGAgTkOBc','photo-1658418205277-6baf0f57b191','Barking Royalty','barkingroyalty','Comida para perro', {'4x3':(0.5,0.62,1.1),'1x1':(0.5,0.62,1.3)}),
 'beer':       ('y2Xjs8fN3Ro','photo-1681422709041-4303ba01721c','felix jiricka','felixjiricka','Botellas de cerveza', {'4x3':(0.5,0.36,1.0),'1x1':(0.5,0.38,1.0)}),
 'restaurant': ('ZCQcnJLFpmc','photo-1770545291905-97a0d837110e','Aysegul Aytören','oldsoulframes','Terraza de restaurante de noche', {'4x3':(0.5,0.55,1.0),'1x1':(0.5,0.55,1.0),'16x9':(0.5,0.55,1.0)}),
 'pharmacy':   ('IIBRFPj5LQk','photo-1622230208995-0f26eba75875','Mariano Baraldi','nature_of_the_experiment','Cruz de farmacia de noche', {'4x3':(0.4,0.5,1.0),'1x1':(0.35,0.5,1.0),'16x9':(0.5,0.5,1.0)}),
 'rider':      ('UdOqQ9i3ouI','photo-1727890193720-c1f19c60e966','Victor Aldabalde','victoraldabalde','Repartidor en moto de noche', {'4x3':(0.4,0.55,1.0),'1x1':(0.35,0.45,1.3),'16x9':(0.5,0.5,1.0)}),
}
def fetch(name):
    raw = f'raw/{name}.jpg'
    if not os.path.exists(raw):
        subprocess.run(['curl','-s','-m','90','-o',raw,f'https://images.unsplash.com/{P[name][1]}?w=2400&q=90&fm=jpg'],check=True)
with ThreadPoolExecutor(6) as ex: list(ex.map(fetch, P))
for i,(name,(uid,path,author,user,subject,crops)) in enumerate(P.items()):
    src = Image.open(f'raw/{name}.jpg').convert('RGB')
    for r,(cx,cy,z) in crops.items():
        export(grade(crop(src,R[r],cx,cy,z),seed=i), f'out/{name}_{r}.webp', max_side=600 if r == '1x1' else 1200)
json.dump({k:v[:5] for k,v in P.items()}, open('picked.json','w'), ensure_ascii=False)
# review sheet: every 4:3 plus 1:1 side by side
names=list(P); W=480
S=Image.new('RGB',(W*4+W*3//4*0, 0))
tiles=[]
for n in names:
    a=Image.open(f'out/{n}_4x3.webp').convert('RGB').resize((W,W*3//4))
    b=Image.open(f'out/{n}_1x1.webp').convert('RGB').resize((W*3//4,W*3//4))
    t=Image.new('RGB',(W+W*3//4+8,W*3//4),'#16100D'); t.paste(a,(0,0)); t.paste(b,(W+8,0)); tiles.append(t)
cols=3; tw,th=tiles[0].size
S=Image.new('RGB',(cols*(tw+12),((len(tiles)+cols-1)//cols)*(th+12)),'#16100D')
for i,t in enumerate(tiles): S.paste(t,((i%cols)*(tw+12),(i//cols)*(th+12)))
S.save('review_all.jpg',quality=85)
w=[n for n in names if '16x9' in P[n][5]]
S2=Image.new('RGB',(2*(640+12),((len(w)+1)//2)*(360+12)),'#16100D')
for i,n in enumerate(w): S2.paste(Image.open(f'out/{n}_16x9.webp').convert('RGB').resize((640,360)),((i%2)*652,(i//2)*372))
S2.save('review_16x9.jpg',quality=85)
print(len(os.listdir('out')),'files', sum(os.path.getsize('out/'+f) for f in os.listdir('out'))//1024,'KB')
