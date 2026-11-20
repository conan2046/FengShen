import fs from 'node:fs/promises';
import { FileBlob, SpreadsheetFile } from '@oai/artifact-tool';

const report = JSON.parse(await fs.readFile('assets/sprites/conversion_report.json', 'utf8')).records;
const ids = [43,44,45,46,47,48,49,50,51,123,124,125, ...Array.from({length:34}, (_, i) => 126+i)];
if (report.length !== ids.length) throw Error('Spine 数量不匹配');
const file = 'Luban/Datas/base/Z-资源_Asset.xlsx';
const book = await SpreadsheetFile.importXlsx(await FileBlob.load(file));
const sheet = book.worksheets.getItem('Asset');
for (let i=0;i<report.length;i++) {
  const item=report[i], id=ids[i], stem=item.source.replace(/\.skel$/, '');
  const row = i<9 ? 47+i : i<12 ? 127+i-9 : 130+i-12;
  const role=i===0?'spine_player':'spine_monster';
  sheet.getRange(`B${row}:G${row}`).values=[[id, `spine_fengshen_${String(i+1).padStart(3,'0')}`, 'spine', role, `sprites/${item.folder}/${stem}.json`, `封神素材 ${item.folder}（用途待美术确认）`]];
}
book.recalculate();
await (await SpreadsheetFile.exportXlsx(book)).save('.local/migration/Asset.xlsx');
const configFile='Luban/Datas/func/P-配置_Config.xlsx';
const cfgBook=await SpreadsheetFile.importXlsx(await FileBlob.load(configFile));
const cfg=cfgBook.worksheets.getItem('Config');
const spine={enabled:true,ready:ids,player:43,animPlayer:{idle:'Idle',move:'Move',attack:'Atk',hurt:'Hurt',skill:'Skill'},normal:[44,45,46,47,123,124,125],elite:[48,49,50],boss:51,animMonster:{idle:'Idle',move:'Move',attack:'Atk',hurt:'Hurt',die:'Die'},playerSize:850,playerBodyFrac:0.5,bodyFracs:{},sizeScales:{}};
cfg.getRange('E29').values=[[JSON.stringify(spine)]];
cfgBook.recalculate();
await (await SpreadsheetFile.exportXlsx(cfgBook)).save('.local/migration/Config.xlsx');
console.log('Wrote 46 resource mappings and battle animation configuration');
