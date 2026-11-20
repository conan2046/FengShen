"""Generate extended gameplay configuration from the editable workbook."""
import argparse
import json
import math
import shutil
from datetime import datetime
from pathlib import Path
from openpyxl import load_workbook
from lua_table import to_lua

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / 'Luban/Datas/func/X-扩展系统_SystemConfig.xlsx'
ADDITIONAL = ROOT / 'Luban/Datas/func/B-补充配置_Additional.xlsx'
OUTPUT = ROOT / 'scripts/system_config_data.lua'
SHEETS = {'功能解锁':'featureUnlock','转盘权重':'wheel','主线强度':'mainline',
          '试炼规则':'trial','图鉴配置':'atlas','进化配置':'evolution',
          '宠物配置':'pet','技能规则':'skills','流派配置':'builds',
          '离线收益':'offline','排行榜':'ranks'}
REQUIRED = {
 'mainline': {'firstLayer','tiers','referenceThemes','outgoingDamageGrowthByTier','outgoingDamageByLayer'},
 'trial': {'firstLayer','multipliedStats','firstMultiplier','maxMultiplier','capLayer','wheelReward','inheritMainline'},
 'atlas': {'displayImageDirectory','entries','dropRounds','text','tiers','difficultyWeights','pieceGap','grayImageDirectory'},
 'evolution': {'maxLevel','bookExp','perLevel','expFactor'},
 'pet': {'pets','growthScale','attributeBase','attributeGrowth'},
 'skills': {'onboarding','lateDrop','byFamily','conditionEvents','gemSupport'},
 'offline': {'maxPoints','graceSeconds','secondsPerPoint'},
 'ranks': {'fetchLimit','metrics'}, 'wheel': {'weights','autoOperateDelay'},
}

def numeric_keys(value):
    if isinstance(value, list): return [numeric_keys(v) for v in value]
    if isinstance(value, dict):
        return {int(k) if isinstance(k,str) and k.isdigit() else k: numeric_keys(v) for k,v in value.items()}
    return value

def read():
    wb = load_workbook(SOURCE, data_only=True, read_only=True)
    result = {}
    try:
        for sheet_name, name in SHEETS.items():
            sheet = wb[sheet_name]
            result[name] = {}
            entries, weights = [], {}
            seen = set()
            for row in sheet.iter_rows(min_row=2, values_only=True):
                if not row or row[0] is None: continue
                key, raw = str(row[0]), row[1]
                if key in seen: raise ValueError(f'{sheet_name}: 重复键 {key}')
                seen.add(key)
                try: value = numeric_keys(json.loads(str(raw)))
                except Exception as e: raise ValueError(f'{sheet_name}.{key}: JSON 无效') from e
                if name in ('atlas','pet') and key.startswith(('entries:','pets:')):
                    if not isinstance(value,dict) or value.get('id') != key.split(':',1)[1]:
                        raise ValueError(f'{sheet_name}.{key}: ID 不匹配')
                    entries.append(value)
                elif name == 'builds':
                    if not isinstance(value,dict) or value.get('id') != key:
                        raise ValueError(f'{sheet_name}.{key}: ID 不匹配')
                    entries.append(value)
                elif name == 'wheel' and key.startswith('slot:'):
                    weights[int(key.split(':',1)[1])] = value
                else: result[name][key] = value
            if name == 'atlas': result[name]['entries'] = entries
            if name == 'pet': result[name]['pets'] = entries
            if name == 'builds': result[name] = entries
            if name == 'wheel':
                if set(weights) != set(range(1,33)): raise ValueError('转盘必须配置 32 个格位')
                result[name]['weights'] = [weights[i] for i in range(1,33)]
    finally: wb.close()
    wb = load_workbook(ADDITIONAL, data_only=True, read_only=True)
    try:
        for sheet, name in (('兑换规则','exchange'),('流派前期规则','buildRules'),('音效补充','extraAudio')):
            values = {}
            for row in wb[sheet].iter_rows(min_row=2, values_only=True):
                if not row or row[0] is None: continue
                key = str(row[0])
                if key in values: raise ValueError(f'{sheet}: 重复键 {key}')
                try: values[key] = numeric_keys(json.loads(str(row[1])))
                except Exception as e: raise ValueError(f'{sheet}.{key}: JSON 无效') from e
            result[name] = values
    finally: wb.close()
    for name, keys in REQUIRED.items():
        missing = keys - set(result[name])
        if missing: raise ValueError(f'{name} 缺少配置: {sorted(missing)}')
    for key in ('atlas','pet','evolution','rank','trial','autoSynth'):
        v=result['featureUnlock'].get(key)
        if type(v) is not int or v<1: raise ValueError(f'功能解锁.{key} 必须为正整数')
    weights=result['wheel']['weights']
    if any(isinstance(w,bool) or not isinstance(w,(int,float)) or not math.isfinite(w) or w<0 for w in weights) or sum(weights)<=0:
        raise ValueError('转盘权重须为非负有限数，合计必须大于 0')
    delay=result['wheel']['autoOperateDelay']
    if isinstance(delay,bool) or not isinstance(delay,(int,float)) or not math.isfinite(delay) or delay<=0:
        raise ValueError('转盘自动操作时间必须为正数')
    for group in ('atlas','pet'):
        rows=result[group]['entries' if group=='atlas' else 'pets']
        if not rows or len({r['id'] for r in rows})!=len(rows): raise ValueError(group+' ID 缺失或重复')
    atlas=result['atlas']
    rounds=atlas['dropRounds']
    if not isinstance(rounds,list) or not rounds: raise ValueError('图鉴掉落轮次不能为空')
    for r in rounds:
        if (r.get('tier') not in atlas['tiers'] or type(r.get('weight')) is not int or r['weight']<0
            or type(r.get('minSeconds')) is not int or type(r.get('maxSeconds')) is not int
            or r['minSeconds']<0 or r['maxSeconds']<r['minSeconds']):
            raise ValueError(f'图鉴掉落轮次无效: {r}')
    if sum(r['weight'] for r in rounds)<=0: raise ValueError('图鉴轮次权重合计必须大于0')
    for entry in atlas['entries']:
        if entry.get('tier') not in atlas['tiers'] or type(entry.get('poolWeight')) is not int or entry['poolWeight']<0:
            raise ValueError(f'图鉴类别或权重无效: {entry.get("id")}')
        if not entry.get('pieces') or any(atlas['difficultyWeights'].get(p,0)<=0 for p in entry['pieces']):
            raise ValueError(f'图鉴碎片权重无效: {entry.get("id")}')
        if any(r['pieces']>len(entry['pieces']) for r in atlas['tiers'][entry['tier']]['rewards']):
            raise ValueError(f'图鉴奖励门槛超出碎片数: {entry.get("id")}')
    for key in ('attributeBase','attributeGrowth'):
        value=result['pet'][key]
        if isinstance(value,bool) or not isinstance(value,(int,float)) or not math.isfinite(value) or value<0:
            raise ValueError(f'宠物 {key} 必须是非负有限数')
    if not result['builds'] or len({r['id'] for r in result['builds']})!=len(result['builds']):
        raise ValueError('流派 ID 缺失或重复')
    exchange=result['exchange']
    if (not isinstance(exchange.get('unlockQuality'),str) or type(exchange.get('unlockCount')) is not int
        or exchange['unlockCount']<1 or not isinstance(exchange.get('allowedQualities'),list)
        or not exchange['allowedQualities'] or len(set(exchange['allowedQualities']))!=len(exchange['allowedQualities'])):
        raise ValueError('兑换开放品质、数量或可兑换品质无效')
    build=result['buildRules']
    for key in ('openingDefaultLayerLimit','openingAttackUntilLayer'):
        if type(build.get(key)) is not int or build[key]<1: raise ValueError(f'流派前期规则 {key} 必须为正整数')
    multiplier=build.get('openingAttackMultiplier')
    if isinstance(multiplier,bool) or not isinstance(multiplier,(int,float)) or not math.isfinite(multiplier) or multiplier<=0:
        raise ValueError('流派前期攻击权重倍率必须为正数')
    tick=result['extraAudio'].get('wheel_tick')
    if not isinstance(tick,dict) or not (ROOT/'assets'/str(tick.get('path',''))).is_file():
        raise ValueError('转盘音效文件不存在')
    return result

def build():
    return '-- Generated by Luban/gen_system_config.py; edit X-扩展系统_SystemConfig.xlsx.\nreturn '+to_lua(read())+'\n'

def main():
    ap=argparse.ArgumentParser()
    ap.add_argument('--check',action='store_true')
    ap.add_argument('--apply',action='store_true')
    ap.add_argument('--allow-change',action='store_true')
    ap.add_argument('--out',type=Path,default=OUTPUT)
    args=ap.parse_args(); text=build()
    changed=not args.out.exists() or args.out.read_text(encoding='utf8')!=text
    if args.check:
        if changed:
            raise SystemExit('扩展系统数据与源表不一致')
        print('扩展系统源表与 Lua 一致')
    elif args.apply:
        if changed and args.out.exists() and not args.allow_change:
            raise SystemExit('扩展系统存在差异；核对后使用 --apply --allow-change')
        if args.out.exists() and changed:
            backup=ROOT/'.local/data-table-backups'
            backup.mkdir(parents=True,exist_ok=True)
            shutil.copy2(args.out,backup/('system-'+datetime.now().strftime('%Y%m%d-%H%M%S-%f')+'.lua'))
        args.out.write_text(text,encoding='utf8',newline='\n')
        print('已生成',args.out)
    elif changed:
        raise SystemExit('扩展系统存在差异；检查后使用 --apply --allow-change')
    else: print('扩展系统源表与 Lua 一致')
if __name__=='__main__': main()
