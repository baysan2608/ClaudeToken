from PIL import Image
import sys
new=sys.argv[1]
def sh(fs,box,out,w=640):
    h=int(w*(box[3]-box[1])/(box[2]-box[0])); s=Image.new('RGB',(w*len(fs),h*2+6),(255,255,255))
    for r,d in enumerate(('old_lab',new)):
        for i,f in enumerate(fs): s.paste(Image.open(f'{d}/{f}.jpg').crop(box).resize((w,h),Image.LANCZOS),(i*w,r*(h+6)))
    s.save(out,quality=92)
sh(['flare_p_0.10','flare_p_0.22','flare_p_0.36'],(400,140,900,500),f'pair_flare_back_{new}.jpg')
sh(['through_p_0.12','through_p_0.22','through_p_0.38'],(340,200,980,560),f'pair_flare_side_{new}.jpg')
sh(['lava_p_0.60','lava_p_1.00','flare_r_0.25'],(400,140,900,500),f'pair_lava_{new}.jpg')
