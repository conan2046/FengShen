// 仅组图集。原图留在美术工程。node Luban/pack_hero_profile.cjs <Art/UI/Icon>
const path = require('node:path')
const fs = require('node:fs')
const sharp = require('sharp')
const root = process.argv[2]
const sprites = []
async function add(file, index, columns, y, w, h) {
  // 固定两像素透明边，保留图像比例。外观最大实际显示 112、144、212×88。
  const image = sharp(path.join(root,file)).ensureAlpha().trim({threshold: 2})
  const input = await image.resize(w-4,h-4,{fit:'contain',background:'#00000000'}).png().toBuffer()
  sprites.push({input,left:index%columns*w,top:y+Math.floor(index/columns)*h})
}
async function pack(){
  for(let i=1;i<=27;i++) await add('Mask/Mask_'+String(i).padStart(3,'0')+'.png',i-1,8,0,116,116)
  for(let i=0;i<=11;i++){
    let file='AvatarFrame/AvatarFrame_'+String(i).padStart(3,'0')+'.png'
    if(!fs.existsSync(path.join(root,file)) && i===8) file+='.png'
    await add(file,i,6,464,148,148)
  }
  for(let i=1;i<=19;i++) await add('Title/Title_'+String(i).padStart(3,'0')+'.png',i-1,4,760,216,92)
  await sharp({create:{width:928,height:1220,channels:4,background:'#00000000'}})
    .composite(sprites).png({compressionLevel:9}).toFile(path.join(__dirname,'../assets/image/ui_atlases/hero_profile.png'))
  require('./quantize_atlas.cjs').quantize(path.join(__dirname,'../assets/image/ui_atlases/hero_profile.png'))
}
pack().catch(e=>{console.error(e);process.exitCode=1})
