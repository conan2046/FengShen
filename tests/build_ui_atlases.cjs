// The former navigation and combat glyph pages now share the common UI atlas.
require('./build_common_ui_atlas.cjs')()
  .then(()=>require('../Luban/quantize_atlas.cjs').quantize('--all'))
  .catch(e=>{console.error(e);process.exitCode=1});
