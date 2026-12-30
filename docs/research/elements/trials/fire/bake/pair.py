from PIL import Image
r=[]
for f in ('now_kiln/flare_p_0.10.jpg','now_kiln/flare_p_0.22.jpg','now_kiln/flare_p_0.36.jpg','projected_flare_p_0.10.jpg','projected_flare_p_0.22.jpg','projected_flare_p_0.36.jpg'): r.append(Image.open(f).crop((440,170,880,500)).resize((640,480),Image.LANCZOS))
s=Image.new('RGB',(1920,960))
for i,x in enumerate(r): s.paste(x,((i%3)*640,(i//3)*480))
s.save('pair_kiln_projected.jpg',quality=92)
