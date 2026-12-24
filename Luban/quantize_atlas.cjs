// 打包完成且原像素验证通过后再压缩。Python 和 Node 端共用同一规则。
const fs = require('node:fs')
const path = require('node:path')
const {createHash} = require('node:crypto')
const {execFileSync} = require('node:child_process')

function quantize(...files) {
  const windows = process.platform === 'win32' && !process.env.PNGQUANT_PYTHON
  const python = process.env.PNGQUANT_PYTHON || (windows ? 'py' : 'python3')
  const args = [path.join(__dirname, 'pngquant_atlas.py'), ...files]
  if (windows) args.unshift('-3')
  execFileSync(python, args, {stdio:'inherit', windowsHide:true})
}

// 原散图已移除时优先使用同版无损页，以免多次打包累积量化误差。
function source(file) {
  const digest = createHash('sha256').update(fs.readFileSync(file)).digest('hex')
  const master = path.join(__dirname, '../.local/atlas-originals', digest + '.png')
  return fs.existsSync(master) ? master : file
}
module.exports = {quantize, source}
