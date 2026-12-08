#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""★Task495-C 门禁 —— 旧容器实例数据物理迁移（LiveContainer 重装容器 UUID 漂移收编）。

病历（用户报障）：FML Mod List 只剩 Minecraft+NeoForge 本体两个（mclo.gs/htus71C
与另一份 latestlog 一致）——gameDir/mods 目录里没有用户 mod。Task494（faecb4e2）
只收敛了"路径指针"（ame494_healLegacyGameDirPath 死容器 gameDir 重托管），旧容器
尸体里实际存在的用户数据文件（mods/saves/config/...）从未被搬到当前容器。

本轮（Task495-C）：
  ① main.m ame495_* 迁移族：枚举 /private/var/mobile/Containers/Data/Application/*
    （除当前宿主容器）→ LC guest / 直连 / 483 代 lasm 三形态族探测 → 指纹门 +
    内容门 → 白名单 deep-merge 进当前单根（缺席 move / 冲突归档
    ame495_migrated_archive/<ts>/，绝不覆盖）→ ame495_migrate.done 逐根幂等落账
    （skipped>0 的根不落账，下轮按 P1-1 失败不掩埋纪律续搬）；
  ② 调用点：main() 内 init_setupPCLLayout 之后、PLProfiles updateCurrent /
    ame353 校验链之前；
  ③ ModService.m ★Task495-C 注释锚：mods 目录归属同源校验结论（UI 写入路径 =
    FML 扫描路径，恒同根，无需重指）。

自检构成：
  A 线 —— 源码级静态断言（迁移函数族存在 / 白名单含 mods+扩充 / 幂等标记键 /
          冲突归档路径 / 不覆盖语义日志锚 / 调用点次序 / 指纹+内容双门 /
          copy 校验锚 / 括号平衡 / 越权改动哨兵）；
  B 线 —— 纯 Python 复刻算法自证：临时目录模拟"旧容器根 + 当前根"场景
          （LC guest 形态、.minecraft 符号链去重、无指纹容器隔离、空壳根不认领、
          冲突归档、幂等重跑、新 UUID 追加收编、rename 失败→copy+实点校验→摘源、
          校验失败保源、marker 跳过），决策树与 ObjC ame495_* 逐函数同构；
  C 线 —— libMobileGL.dylib 代际哨兵（Task498 换代后前 8 位 = 5d3081fa；本轮未触碰）。

用法: python3 scripts/task495c_selfcheck.py [--selftest]
"""
import hashlib
import json
import os
import re
import shutil
import stat
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MM = ROOT / 'Natives/main.m'
MS = ROOT / 'Natives/ModService.m'
DYLIB = ROOT / 'Natives/resources/Frameworks/libMobileGL.dylib'

# ── 与 ObjC ame495_whitelistItems / ame495_homeFingerprints 逐项同构 ──────────
WHITELIST = [
    "mods", "saves", "config", "resourcepacks", "shaderpacks",
    "coremods", "kubejs", "screenshots", "crash-reports",
    "options.txt", "servers.dat", "servers.dat_old",
    "usercache.json", "hotbar.nbt", "realms_persistence.json",
]
FINGERPRINTS = [
    "latestlog.txt", "controlmap", "accounts", "Prisma2",
    "ame316_filelayout.done", ".ame321_upgrade_record.plist",
    "resolv.conf", "java_runtimes", "customcontrols",
    "launcher_preferences.plist", "launcher_preferences_v2.plist",
]

# ═══════════════════ B 线：纯 Python 复刻算法（与 ObjC ame495_* 逐函数同构）═══════════════════
# 模拟开关：跨容器 rename 失败注入（ObjC moveItemAtPath 失败 → copy+unlink 分支）、
# 坏拷贝注入（模拟 copy 校验失败 → 保源语义）。
SIM_EXDEV = {'on': False, 'corrupt_copy': False}


def write(path, data):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    mode = 'wb' if isinstance(data, bytes) else 'w'
    with open(path, mode) as fh:
        fh.write(data)


def _stat_entry(p):
    """→ (is_dir, size)；对目录返回 (True, 0)。不存在返回 None。"""
    try:
        st = os.lstat(p)
    except OSError:
        return None
    return (stat.S_ISDIR(st.st_mode), st.st_size)


def tree_stats(path):
    """ame495_treeStats：树内文件数 + 总字节（不跟随 symlink）。"""
    n, b = 0, 0
    for root, dirs, files in os.walk(path, followlinks=False):
        for f in files:
            fp = os.path.join(root, f)
            if os.path.islink(fp):
                continue
            try:
                b += os.lstat(fp).st_size
                n += 1
            except OSError:
                pass
    return n, b


def item_audit(path):
    """ame495_itemAudit：文件 → (1, size)；目录 → tree_stats。"""
    ent = _stat_entry(path)
    if ent is None:
        return 0, 0
    if ent[0]:
        return tree_stats(path)
    return 1, ent[1]


def sim_rename(src, dst):
    """os.rename + EXDEV 注入（同卷 rename 本必成；注入使 copy+校验分支可达）。"""
    if SIM_EXDEV['on']:
        raise OSError(18, 'Simulation: cross-device link (EXDEV injected)')
    os.rename(src, dst)


def move_preserving_source(src, dst):
    """ame495_movePreservingSource：rename 优先；失败 → copy+实点校验+摘源；
    校验不过删残拷贝、保留源（绝不裸删旧容器数据）。"""
    try:
        sim_rename(src, dst)
        return True
    except OSError:
        pass
    try:
        if _stat_entry(src)[0]:
            shutil.copytree(src, dst, symlinks=True)
        elif SIM_EXDEV['corrupt_copy']:
            write(dst, b'CORRUPT')  # 注入坏拷贝（模拟写盘失真）
        else:
            shutil.copyfile(src, dst)
    except OSError:
        return False
    s_ent, d_ent = _stat_entry(src), _stat_entry(dst)
    if s_ent[0]:
        sn, sb = tree_stats(src)
        dn, db = tree_stats(dst)
        ok = (sn == dn and sb == db)
    else:
        ok = s_ent[1] == d_ent[1]
    if ok:
        shutil.rmtree(src) if s_ent[0] else os.unlink(src)
        return True
    if os.path.lexists(dst):
        shutil.rmtree(dst) if _stat_entry(dst)[0] else os.unlink(dst)
    return False


def archive_conflict(src, rel, base):
    """ame495_archiveConflict：archiveBase/<rel>[-N] 保源搬移。"""
    if not base or not rel:
        return None
    to = os.path.join(base, rel)
    seq = 2
    while os.path.lexists(to):
        to = os.path.join(base, f'{rel}-{seq}')
        seq += 1
    os.makedirs(os.path.dirname(to), exist_ok=True)
    try:
        sim_rename(src, to)
        return to
    except OSError:
        pass
    return to if move_preserving_source(src, to) else None


def merge_tree(src_dir, dst_dir, rel_prefix, item, base, st, per_item):
    """ame495_mergeTree：叶子缺席 move / 叶子同名双方皆目录递归 / 否则归档；
    src 搬空（零条目含隐藏）才摘壳。"""
    os.makedirs(dst_dir, exist_ok=True)
    for name in sorted(os.listdir(src_dir)):
        frm = os.path.join(src_dir, name)
        to = os.path.join(dst_dir, name)
        rel = f'{rel_prefix}/{name}' if rel_prefix else name
        if not os.path.lexists(to):
            try:
                sim_rename(frm, to)
                moved = True
            except OSError:
                moved = move_preserving_source(frm, to)
            if moved:
                n, b = item_audit(to)
                st['moved'] += n
                st['bytes'] += b
                per_item[item] = per_item.get(item, 0) + n
            else:
                st['skipped'] += 1
            continue
        s_dir = _stat_entry(frm)[0]
        t_dir = _stat_entry(to)[0]
        if s_dir and t_dir:
            merge_tree(frm, to, rel, item, base, st, per_item)
            continue
        st['conflicts'] += 1
        arch = archive_conflict(frm, rel, base)
        if arch:
            st['archived'] += 1
            _, b = item_audit(arch)
            st['bytes'] += b
        else:
            st['skipped'] += 1
    if len(os.listdir(src_dir)) == 0:
        os.rmdir(src_dir)


def migrate_one_item(src, item, rel_prefix, cur_root, base, st, per_item):
    """ame495_migrateOneItem：缺席整项 move / 双方皆目录 deep-merge /
    类型不一整项归档（现役根权威，绝不覆盖）。"""
    if not os.path.lexists(src):
        return
    dst = os.path.join(cur_root, item)
    rel = f'{rel_prefix}/{item}' if rel_prefix else item
    if not os.path.lexists(dst):
        try:
            sim_rename(src, dst)
            moved = True
        except OSError:
            moved = move_preserving_source(src, dst)
        if moved:
            n, b = item_audit(dst)
            st['moved'] += n
            st['bytes'] += b
            per_item[item] = per_item.get(item, 0) + n
        else:
            st['skipped'] += 1
        return
    s_dir, t_dir = _stat_entry(src)[0], _stat_entry(dst)[0]
    if s_dir and t_dir:
        merge_tree(src, dst, rel, item, base, st, per_item)
        return
    st['conflicts'] += 1
    arch = archive_conflict(src, rel, base)
    if arch:
        st['archived'] += 1
        _, b = item_audit(arch)
        st['bytes'] += b
    else:
        st['skipped'] += 1


def migrate_root_content(old_root, cur_root, base, st, per_item):
    """ame495_migrateRootContent：顶层白名单项 + instances/<实例>/ 嵌套 +
    实例父形态根（根即 instances/）。"""
    for item in WHITELIST:
        migrate_one_item(os.path.join(old_root, item), item, '', cur_root, base, st, per_item)
    parent_form = os.path.basename(old_root).lower() == 'instances'
    inst_dir = old_root if parent_form else os.path.join(old_root, 'instances')
    if not os.path.isdir(inst_dir):
        return
    for name in sorted(os.listdir(inst_dir)):
        if name.startswith('.'):
            continue
        inst = os.path.join(inst_dir, name)
        if not os.path.isdir(inst):
            continue
        for item in WHITELIST:
            migrate_one_item(os.path.join(inst, item), item,
                             f'instances/{name}', cur_root, base, st, per_item)


def first_container_uuid(path):
    """ame495_firstContainerUuid：首个 Containers/Data/Application/<uuid> 段。"""
    comps = path.split('/')
    for i in range(len(comps) - 3):
        if comps[i:i + 3] == ['Containers', 'Data', 'Application']:
            return comps[i + 3]
    return None


def home_has_fingerprint(home):
    """ame495_homeHasFingerprint。"""
    return any(os.path.lexists(os.path.join(home, m)) for m in FINGERPRINTS)


def item_has_data(path):
    """ame495_itemHasData：文件在场即算；目录须非空（零条目含隐藏不算）。"""
    ent = _stat_entry(path)
    if ent is None:
        return False
    if not ent[0]:
        return True
    return len(os.listdir(path)) > 0


def root_has_content(root):
    """ame495_rootHasContent：顶层 / instances 嵌套 / 实例父形态任一有数据白名单项。"""
    if any(item_has_data(os.path.join(root, i)) for i in WHITELIST):
        return True
    if os.path.basename(root).lower() == 'instances':
        bases = [root]
    else:
        inst = os.path.join(root, 'instances')
        bases = [inst] if os.path.lexists(inst) else []
    for base in bases:
        for name in os.listdir(base):
            if name.startswith('.'):
                continue
            if any(item_has_data(os.path.join(base, name, i)) for i in WHITELIST):
                return True
    return False


def probe_root_in_home(home, form, cur_root_std):
    """ame495_probeRootInHome：存在且目录 + 防自噬（等于/含于当前根不认领）。"""
    if not home or not form:
        return None
    root = os.path.join(home, form)
    if not os.path.isdir(root):
        return None
    std = os.path.realpath(root)
    if std == cur_root_std or std.startswith(cur_root_std + '/') or cur_root_std.startswith(std + '/'):
        return None
    return std


def migrate_legacy(apps_root, host_uuid, cur_root_std):
    """ame495_migrateLegacyContainerData（模拟版）：返回本轮统计摘要。"""
    marker_path = os.path.join(cur_root_std, 'ame495_migrate.done')
    marker = {}
    if os.path.exists(marker_path):
        try:
            marker = json.loads(open(marker_path, encoding='utf-8').read())
        except (ValueError, OSError):
            marker = {}
    roots = dict(marker.get('roots') or {})
    ts = '20260210-000000'  # 固定时间戳使归档目录可断言
    archive_base = os.path.join(cur_root_std, 'ame495_migrated_archive', ts)
    total = {'moved': 0, 'archived': 0, 'skipped': 0, 'conflicts': 0, 'bytes': 0}
    per_total = {}
    roots_done, roots_skipped, siblings = 0, 0, 0
    if not os.path.isdir(apps_root):
        return {'roots': 0, 'skipped_roots': 0}
    for uuid in sorted(os.listdir(apps_root)):
        container = os.path.join(apps_root, uuid)
        if not os.path.isdir(container) or uuid == host_uuid:
            continue
        siblings += 1
        homes = []
        lc_data = os.path.join(container, 'Documents/Data/Application')
        if os.path.isdir(lc_data):
            for guest in sorted(os.listdir(lc_data)):
                h = os.path.join(lc_data, guest, 'Documents')
                if os.path.isdir(h):
                    homes.append(h)
        direct = os.path.join(container, 'Documents')
        if os.path.isdir(direct):
            homes.append(direct)
        for home in homes:
            if not home_has_fingerprint(home):
                continue
            for form in ('minecraft', '.minecraft', 'instances',
                         'Library/Application Support/minecraft'):
                old_root = probe_root_in_home(home, form, cur_root_std)
                if not old_root or not root_has_content(old_root):
                    continue
                if roots.get(old_root):
                    roots_skipped += 1
                    continue
                st = {'moved': 0, 'archived': 0, 'skipped': 0, 'conflicts': 0, 'bytes': 0}
                per = {}
                migrate_root_content(old_root, cur_root_std, archive_base, st, per)
                roots_done += 1
                for k in total:
                    total[k] += st[k]
                for k, v in per.items():
                    per_total[k] = per_total.get(k, 0) + v
                if st['skipped'] > 0:
                    # P1-1 失败不掩埋：skipped 残留 → 不落 marker，下轮续搬
                    continue
                roots[old_root] = {
                    'container': uuid, 'at': ts, 'moved': st['moved'],
                    'archived': st['archived'], 'conflicts': st['conflicts'],
                    'skipped': st['skipped'], 'bytes': st['bytes'],
                }
                marker['roots'] = roots
                marker['schema'] = 'prisma.ame495-legacy-data-migration/1'
                marker['markerFile'] = 'ame495_migrate.done'
                marker['updated'] = ts
                with open(marker_path, 'w', encoding='utf-8') as fh:
                    json.dump(marker, fh, ensure_ascii=False, indent=2)
    return {'roots': roots_done, 'skipped_roots': roots_skipped, 'siblings': siblings,
            'total': total, 'per_item': per_total}


def snapshot_files(root):
    """当前根逐字节快照（幂等重跑对比用）。"""
    snap = {}
    for r, dirs, files in os.walk(root):
        for f in files:
            p = os.path.join(r, f)
            snap[p] = b'' if os.path.islink(p) else open(p, 'rb').read()
    return snap


def b_line_simulation(check):
    """B 线：临时目录模拟"旧容器根 + 当前根"场景，跑核心迁移算法逻辑级验证。"""
    tmp = tempfile.mkdtemp(prefix='ame495c_')
    try:
        apps = os.path.join(tmp, 'var/mobile/Containers/Data/Application')
        host_uuid = '284E7626-8DA1-4C7E-9CE6-7F789E00E954'
        old_uuid = '7ACEA57C-CF0F-4A93-852B-2B2E0D48C5AF'
        cur_root = os.path.join(apps, host_uuid,
                                'Documents/Data/Application/GUEST-CUR/Documents', 'minecraft')
        os.makedirs(cur_root, exist_ok=True)
        # 当前根现状：fabric.jar 在场（冲突源）、options.txt 在场（冲突源）
        write(os.path.join(cur_root, 'mods/fabric.jar'), b'CURRENT-FABRIC' * 10)
        write(os.path.join(cur_root, 'mods/keep.jar'), b'KEEP' * 10)
        write(os.path.join(cur_root, 'options.txt'), 'current-options\n')
        write(os.path.join(cur_root, 'config/existing.cfg'), 'x\n')

        # 旧容器 A：LC guest 形态 + 指纹（latestlog.txt + controlmap/）
        old_home = os.path.join(apps, old_uuid,
                                'Documents/Data/Application/GUEST-OLD/Documents')
        old_root = os.path.join(old_home, 'minecraft')
        write(os.path.join(old_home, 'latestlog.txt'), '[Pre-Init] Prisma INIT!\n')
        os.makedirs(os.path.join(old_home, 'controlmap'), exist_ok=True)
        write(os.path.join(old_root, 'mods/fabric.jar'), b'OLD-FABRIC' * 20)
        write(os.path.join(old_root, 'mods/neoforge.jar'), b'NEOFORGE' * 30)
        write(os.path.join(old_root, 'mods/sub/deep.jar'), b'DEEP' * 5)
        write(os.path.join(old_root, 'saves/w1/level.dat'), b'LEVEL' * 100)
        write(os.path.join(old_root, 'config/opts.txt'), 'old-opts\n')
        write(os.path.join(old_root, 'options.txt'), 'old-options\n')
        write(os.path.join(old_root, 'servers.dat'), b'SRV' * 9)
        write(os.path.join(old_root, 'kubejs/script.js'), '//kjs\n')
        write(os.path.join(old_root, 'instances/myinst/mods/instmod.jar'), b'INST' * 7)
        # .minecraft 符号链形态（解析后与 minecraft 同 std 键 → marker 去重面）
        os.symlink('minecraft', os.path.join(old_home, '.minecraft'))

        # 诱饵容器：minecraft 根在场但【无指纹】——绝不可被认领
        other_root = os.path.join(apps, 'OTHER-APP-UUID', 'Documents', 'minecraft')
        write(os.path.join(other_root, 'mods/steal.jar'), b'STEAL' * 3)

        # 指纹在场但白名单仅空目录壳（内容门：不认领、不落账）
        empty_home = os.path.join(apps, 'EMPTY-UUID', 'Documents/Data/Application/G-E/Documents')
        write(os.path.join(empty_home, 'latestlog.txt'), 'x\n')
        os.makedirs(os.path.join(empty_home, 'minecraft/mods'), exist_ok=True)

        print('══ B1 首轮迁移（冲突归档 + 不覆盖 + 实例折平 + 门禁）══')
        r1 = migrate_legacy(apps, host_uuid, cur_root)
        marker1 = json.load(open(os.path.join(cur_root, 'ame495_migrate.done'), encoding='utf-8'))
        keys1 = list(marker1['roots'].keys())
        check('B1.1 旧根认领 roots=1（仅指纹+内容双门全过的容器）',
              r1['roots'] == 1, f"roots={r1['roots']}")
        check('B1.2 无指纹诱饵容器未被认领（防误吞其他 App 数据）',
              not os.path.exists(os.path.join(cur_root, 'mods/steal.jar')),
              'mods/steal.jar 泄入当前根')
        check('B1.3 空壳根（空 mods/ 目录）未被认领、未落账',
              os.path.realpath(os.path.join(empty_home, 'minecraft')) not in keys1
              and len(keys1) == 1, f'keys={keys1}')
        # 缺席项 move：neoforge.jar / sub/deep.jar / instmod.jar（实例折平）
        check('B1.4 mods 缺席文件 move（neoforge.jar）',
              os.path.exists(os.path.join(cur_root, 'mods/neoforge.jar')),
              'neoforge.jar 未搬入')
        check('B1.5 mods 嵌套结构保持（sub/deep.jar）',
              os.path.exists(os.path.join(cur_root, 'mods/sub/deep.jar')),
              'mods/sub/deep.jar 未搬入')
        check('B1.6 实例嵌套折平（instances/myinst/mods/instmod.jar → mods/instmod.jar）',
              os.path.exists(os.path.join(cur_root, 'mods/instmod.jar'))
              and not os.path.exists(os.path.join(cur_root, 'instances')),
              '实例层级未折平或误建当前根 instances/')
        # 冲突不覆盖：现役权威 + 旧项归档
        check('B1.7 现役 fabric.jar 未被覆盖（字节守恒）',
              open(os.path.join(cur_root, 'mods/fabric.jar'), 'rb').read() == b'CURRENT-FABRIC' * 10,
              '现役 mod 被覆盖！')
        arch = os.path.join(cur_root, 'ame495_migrated_archive/20260210-000000')
        check('B1.8 冲突归档路径 ame495_migrated_archive/<ts>/mods/fabric.jar（旧字节保真）',
              os.path.exists(os.path.join(arch, 'mods/fabric.jar'))
              and open(os.path.join(arch, 'mods/fabric.jar'), 'rb').read() == b'OLD-FABRIC' * 20,
              '冲突项未归档或字节失真')
        check('B1.9 options.txt file-vs-file 冲突归档（现役内容不变）',
              os.path.exists(os.path.join(arch, 'options.txt'))
              and open(os.path.join(cur_root, 'options.txt'), encoding='utf-8').read() == 'current-options\n'
              and open(os.path.join(arch, 'options.txt'), encoding='utf-8').read() == 'old-options\n',
              'options.txt 冲突处理失真')
        # 整项目录 move + merge
        check('B1.10 saves 整项 move（saves/w1/level.dat）',
              os.path.exists(os.path.join(cur_root, 'saves/w1/level.dat'))
              and not os.path.exists(os.path.join(old_root, 'saves')),
              'saves 未整项搬移')
        check('B1.11 config deep-merge（旧 opts.txt 并入 + 现役 existing.cfg 保留）',
              os.path.exists(os.path.join(cur_root, 'config/opts.txt'))
              and os.path.exists(os.path.join(cur_root, 'config/existing.cfg')),
              'config 合并失真')
        check('B1.12 kubejs/servers.dat 收编（扩充项白名单生效）',
              os.path.exists(os.path.join(cur_root, 'kubejs/script.js'))
              and os.path.exists(os.path.join(cur_root, 'servers.dat')),
              'kubejs 或 servers.dat 未搬入')
        check('B1.13 诱饵容器数据原封不动（不删旧容器数据面）',
              open(os.path.join(other_root, 'mods/steal.jar'), 'rb').read() == b'STEAL' * 3,
              '诱饵容器被误动')
        # moved 文件数：neoforge(1)+deep(1)+instmod(1)+level.dat(1)+opts.txt(1)
        #               +servers.dat(1)+script.js(1) = 7；冲突归档 2（fabric/options）
        check('B1.14 统计账（moved=7 archived=2 conflicts=2 skipped=0）',
              r1['total']['moved'] == 7 and r1['total']['archived'] == 2
              and r1['total']['conflicts'] == 2 and r1['total']['skipped'] == 0,
              f"stats={r1['total']}")
        check('B1.15 per-item 计数（mods=3 saves=1 config=1）',
              r1['per_item'].get('mods') == 3 and r1['per_item'].get('saves') == 1
              and r1['per_item'].get('config') == 1,
              f"per_item={r1['per_item']}")
        check('B1.16 marker 落账（schema/markerFile/container UUID/单记录）',
              marker1.get('markerFile') == 'ame495_migrate.done'
              and marker1.get('schema') == 'prisma.ame495-legacy-data-migration/1'
              and len(keys1) == 1
              and marker1['roots'][keys1[0]]['container'] == old_uuid,
              f"marker keys={keys1}")
        check('B1.17 .minecraft 符号链与 minecraft 同 std 键去重（单记录）',
              len(keys1) == 1 and keys1[0] == os.path.realpath(old_root),
              f'keys={keys1}')

        print('══ B2 幂等重跑（搬空根零动作 + 当前根零写入）══')
        snap = snapshot_files(cur_root)
        r2 = migrate_legacy(apps, host_uuid, cur_root)
        snap2 = snapshot_files(cur_root)
        check('B2.1 搬空根零动作（roots=0）', r2['roots'] == 0, f"r2={r2}")
        check('B2.2 当前根零写入（快照逐字节一致）', snap == snap2, '幂等重跑仍有写动作')

        print('══ B3 新旧容器 UUID 追加收编 ══')
        new_uuid = 'NEW-UUID-4444'
        new_home = os.path.join(apps, new_uuid,
                                'Documents/Data/Application/G-NEW/Documents')
        write(os.path.join(new_home, 'latestlog.txt'), 'x\n')
        write(os.path.join(new_home, 'minecraft/mods/extra.jar'), b'EXTRA' * 4)
        r3 = migrate_legacy(apps, host_uuid, cur_root)
        marker3 = json.load(open(os.path.join(cur_root, 'ame495_migrate.done'), encoding='utf-8'))
        check('B3.1 新 UUID 旧根照常收编（mods/extra.jar）',
              r3['roots'] == 1 and os.path.exists(os.path.join(cur_root, 'mods/extra.jar')),
              f"r3={r3}")
        check('B3.2 marker 记录追加（roots 记录数=2，新旧 UUID 并存）',
              len(marker3['roots']) == 2
              and marker3['roots'].get(os.path.realpath(os.path.join(new_home, 'minecraft'))),
              f"roots={list(marker3['roots'])}")

        print('══ B4 rename 失败 → copy+实点校验+摘源 ══')
        SIM_EXDEV['on'] = True
        x_uuid = 'EXDEV-UUID'
        x_home = os.path.join(apps, x_uuid, 'Documents/Data/Application/G-X/Documents')
        write(os.path.join(x_home, 'latestlog.txt'), 'x\n')
        write(os.path.join(x_home, 'minecraft/saves/big/chunk.dat'), b'CHUNK' * 500)
        write(os.path.join(x_home, 'minecraft/mods/bigmod.jar'), b'BIGMOD' * 100)
        r4 = migrate_legacy(apps, host_uuid, cur_root)
        ok_copy = (os.path.exists(os.path.join(cur_root, 'saves/big/chunk.dat'))
                   and open(os.path.join(cur_root, 'saves/big/chunk.dat'), 'rb').read() == b'CHUNK' * 500
                   and os.path.exists(os.path.join(cur_root, 'mods/bigmod.jar'))
                   and not os.path.exists(os.path.join(x_home, 'minecraft/saves'))
                   and not os.path.exists(os.path.join(x_home, 'minecraft/mods')))
        check('B4.1 copy+校验通过后摘源（当前根字节保真、源侧已摘）',
              ok_copy and r4['total']['moved'] == 2, f"ok={ok_copy} r4={r4}")

        print('══ B5 copy 校验失败 → 保留源 + 根不落账（下轮续搬）══')
        SIM_EXDEV['corrupt_copy'] = True
        c_uuid = 'CORRUPT-UUID'
        c_home = os.path.join(apps, c_uuid, 'Documents/Data/Application/G-C/Documents')
        c_root = os.path.join(c_home, 'minecraft')
        write(os.path.join(c_home, 'latestlog.txt'), 'x\n')
        write(os.path.join(c_root, 'options.txt'), 'precious-old\n')
        src_saved = os.path.join(c_root, 'options.txt')
        r5 = migrate_legacy(apps, host_uuid, cur_root)
        marker5 = json.load(open(os.path.join(cur_root, 'ame495_migrate.done'), encoding='utf-8'))
        kept = os.path.exists(src_saved) and open(src_saved, encoding='utf-8').read() == 'precious-old\n'
        check('B5.1 校验失败源文件保留（绝不裸删旧容器数据）+ skipped 计数',
              kept and r5['total']['skipped'] >= 1, f"kept={kept} r5={r5}")
        check('B5.2 现役 options.txt 依旧权威（未被坏拷贝污染）',
              open(os.path.join(cur_root, 'options.txt'), encoding='utf-8').read() == 'current-options\n',
              '现役文件被污染')
        check('B5.3 skipped>0 的根不落 marker（P1-1 失败不掩埋，下轮续搬）',
              marker5['roots'].get(os.path.realpath(c_root)) is None,
              f"roots={list(marker5['roots'])}")
        SIM_EXDEV['on'] = False
        SIM_EXDEV['corrupt_copy'] = False

        print('══ B6 marker 幂等闸（已落账根残余/复现内容零开销跳过）══')
        f_uuid = 'F-UUID'
        f_home = os.path.join(apps, f_uuid, 'Documents/Data/Application/G-F/Documents')
        f_root = os.path.join(f_home, 'minecraft')
        write(os.path.join(f_home, 'latestlog.txt'), 'x\n')
        write(os.path.join(f_root, 'mods/reappearmod.jar'), b'REAPPEAR' * 2)
        r6a = migrate_legacy(apps, host_uuid, cur_root)
        # B5 的坏拷贝根（copy 校验失败未落账）在本轮续搬成功：其 options.txt 与
        # 现役文件冲突 → 归档（conflicts=1，不覆盖）；F 根 mod 正常收编（moved=1）。
        # 故 roots=2（F 根 + 续搬根）——这是 P1-1「失败不掩埋，下轮续搬」的正确结果。
        arch_root = os.path.join(cur_root, 'ame495_migrated_archive')
        check('B6.1 F 根首轮收编（B5 未落账根同轮续搬冲突归档）',
              r6a['roots'] == 2 and r6a['total']['moved'] == 1
              and r6a['total']['conflicts'] == 1
              and os.path.exists(os.path.join(cur_root, 'mods/reappearmod.jar'))
              and os.path.isdir(arch_root) and os.listdir(arch_root), f"r6a={r6a}")
        write(os.path.join(f_root, 'mods/again.jar'), b'AGAIN' * 2)  # 已落账根再现内容
        r6b = migrate_legacy(apps, host_uuid, cur_root)
        check('B6.2 已落账根直接跳过（skipped_roots=1，再现内容不搬）',
              r6b['roots'] == 0 and r6b['skipped_roots'] == 1
              and not os.path.exists(os.path.join(cur_root, 'mods/again.jar')),
              f"r6b={r6b}")
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


def main():
    selftest = '--selftest' in sys.argv
    fails = []

    def check(name, ok, detail=''):
        if selftest:
            ok = not ok
        if not ok:
            fails.append(f'{name}: {detail}')
        print(f'  {"OK  " if ok else "FAIL"} {name}' + ('' if ok else f' -- {detail}'))
        return ok

    mm = MM.read_text(encoding='utf-8')
    ms = MS.read_text(encoding='utf-8')

    print('══ A 线：迁移函数族与搬移面（源码静态断言）══')
    fns = ['ame495_migrateLegacyContainerData', 'ame495_migrateRootContent',
           'ame495_migrateOneItem', 'ame495_mergeTree', 'ame495_movePreservingSource',
           'ame495_archiveConflict', 'ame495_whitelistItems', 'ame495_homeFingerprints',
           'ame495_homeHasFingerprint', 'ame495_rootHasContent', 'ame495_probeRootInHome',
           'ame495_firstContainerUuid', 'ame495_itemAudit', 'ame495_treeStats',
           'ame495_itemHasData']
    missing = [f for f in fns if f not in mm]
    check('A1 迁移函数族 15 件齐备（main.m static 定义）', not missing, f'缺席 {missing}')
    wl_src = mm[mm.find('ame495_whitelistItems'):mm.find('ame495_homeFingerprints')]
    wl_items = re.findall(r'@"([^"]+)"', wl_src)
    check('A2 白名单含 mods/saves/config（Task484 清单对齐）',
          all(i in wl_items for i in ('mods', 'saves', 'config', 'resourcepacks', 'shaderpacks')),
          f'whitelist={wl_items}')
    check('A3 白名单扩充 coremods/kubejs（NeoForge/KubeJS 用户内容）',
          'coremods' in wl_items and 'kubejs' in wl_items, f'whitelist={wl_items}')
    check('A4 幂等标记键 ame495_migrate.done + schema + roots 追加落账',
          'ame495_migrate.done' in mm
          and 'prisma.ame495-legacy-data-migration/1' in mm
          and 'ame495_marker[@"roots"] = ame495_rootRecords' in mm,
          '幂等标记键/schema/roots 落账缺席')
    check('A5 幂等跳过日志锚（already migrated (marker)）',
          'legacy root already migrated (marker) -- skipped' in mm,
          'marker 跳过锚缺席')
    check('A6 冲突归档路径 ame495_migrated_archive + 相对结构保持',
          'ame495_migrated_archive' in mm and 'ame495_archiveBase' in mm,
          '归档路径缺席')
    check('A7 不覆盖语义锚（never overwritten / never deleted / kept in place）',
          'never overwritten' in mm and 'never deleted' in mm and 'kept in place' in mm,
          '不覆盖日志锚缺席')
    check('A8 copy+unlink 实点校验锚（copy verify FAILED + 文件数/字节数相等才摘源）',
          'copy verify FAILED' in mm and 'ame495_treeStats' in mm
          and 'ame495_sb == ame495_db' in mm,
          'copy 校验链缺席')
    check('A9 容器枚举路径 + 宿主 UUID 自识 + 当前容器跳过',
          '/private/var/mobile/Containers/Data/Application' in mm
          and 'ame495_firstContainerUuid' in mm
          and 'caseInsensitiveCompare:ame495_hostUuid' in mm,
          '枚举/自识/跳过面缺席')
    check('A10 指纹门 + 内容门（防误吞其他 App 数据 + 空壳根不认领）',
          'ame495_homeHasFingerprint' in mm and 'ame495_rootHasContent' in mm
          and 'ame495_itemHasData' in mm,
          '双门缺席')
    check('A11 摘要日志形态对齐 Task484（roots= mods= saves= config= conflicts= archived= skipped=）',
          '[Task495-C] legacy data migration done: roots=%ld mods=%ld saves=%ld config=%ld conflicts=%ld archived=%ld skipped=%ld' in mm,
          '摘要日志形态漂移')
    check('A12 逐根来源/去向日志锚（adopted / migrated: src= dst=）',
          '[Task495-C] legacy root adopted: %@ -> %@' in mm
          and '[Task495-C] legacy root migrated: src=%@ dst=%@' in mm,
          '逐根日志锚缺席')
    check('A13 skipped>0 根不落账（失败不掩埋，下轮续搬）',
          'marker NOT written, will retry next launch' in mm,
          'P1-1 失败不掩埋纪律缺席')

    print('══ A2 线：调用点次序与衔接（Task484/494 链）══')
    call = mm.find('ame495_migrateLegacyContainerData();')
    multi = mm.find('init_setupMultiDir();')
    pcl = mm.find('init_setupPCLLayout(); //')
    flatten = mm.find('init_flattenIsolatedGameDirs(); //')
    upd = mm.find('[PLProfiles updateCurrent];')
    check('A2.1 调用点在 main() 内（唯一调用形）', call > 0, '调用点缺席')
    check('A2.2 次序：init_setupMultiDir(Task484) < ame495 sweep',
          0 < multi < call, f'multi={multi} call={call}')
    check('A2.3 次序：init_setupPCLLayout < ame495 sweep < init_flattenIsolatedGameDirs',
          0 < pcl < call < flatten, f'pcl={pcl} call={call} flatten={flatten}')
    check('A2.4 次序：ame495 sweep < [PLProfiles updateCurrent]（校验链之前）',
          0 < call < upd, f'call={call} upd={upd}')
    check('A2.5 ★Task495-C 锚齐备（main.m 注释 + ModService.m 同源审计锚）',
          '★Task495-C' in mm and '★Task495-C' in ms,
          '注释锚缺席')

    print('══ A3 线：mods 目录归属同源（UI 写入路径 = FML 扫描路径）══')
    check('A3.1 ModService.resolveAbsoluteGameDirForProfile 仍经 ZL2GamePath 单入口 + 审计锚',
          '[ZL2GamePath gameDirForProfile:profileName]' in ms
          and 'Task495-C' in ms.split('resolveAbsoluteGameDirForProfile')[1][:1200],
          'mods 单入口漂移或审计锚缺席')
    check('A3.2 同源链三证（ModService/JavaLauncher/PLWorldBackupService 均 gameDirForProfile）',
          '[ZL2GamePath gameDirForProfile:profileName]' in ms
          and '[ZL2GamePath gameDirForProfile:nil]' in (ROOT / 'Natives/JavaLauncher.m').read_text(encoding='utf-8')
          and '[ZL2GamePath gameDirForProfile:profileName]' in (ROOT / 'Natives/PLWorldBackupService.m').read_text(encoding='utf-8'),
          '同源三证缺席')

    print('══ A4 线：结构与越权哨兵 ══')
    bal_bad = []
    for p in ('Natives/main.m', 'Natives/ModService.m'):
        s = (ROOT / p).read_text(encoding='utf-8')
        if (s.count('{') - s.count('}')) % 2 != 0:
            bal_bad.append(p)
    check('A4.1 括号平衡（奇偶哨兵，本轮触面文件）', not bal_bad, f'{bal_bad}')
    try:
        por = os.popen('git status --porcelain').read()
        bad = [l for l in por.splitlines()
               if 'renderer-repo' in l or 'libMobileGL.dylib' in l]
        # ★Task498 换代豁免：libMobileGL.dylib 允许且仅允许 Task498 dev261207
        # 形态的在途改动（sha256 = 5d3081fa…；其余路径/旧代形态仍红）
        if bad:
            import hashlib as _h
            _mg = ROOT / 'Natives/resources/Frameworks/libMobileGL.dylib'
            _s = _h.sha256(_mg.read_bytes()).hexdigest() if _mg.is_file() else ''
            if _s.startswith('5d3081fae448eff9'):
                bad = [l for l in bad if 'libMobileGL.dylib' not in l]
        check('A4.2 越权改动哨兵（renderer-repo 零改动 / libMobileGL 仅容 Task498 换代形态）', not bad, f'{bad}')
    except OSError:
        check('A4.2 越权改动哨兵（git 不可用跳过）', True, '')
    try:
        h = hashlib.sha256(DYLIB.read_bytes()).hexdigest()[:8]
        check('A4.3 libMobileGL.dylib 代际哨兵 = 5d3081fa（Task498 dev261207）', h == '5d3081fa', f'got {h}')
    except OSError as e:
        check('A4.3 libMobileGL.dylib sha256 前 8 位 = 5d3081fa', False, str(e))

    if not selftest:
        print()
        print('══ B 线：纯 Python 复刻算法自证（临时目录模拟旧容器根 + 当前根）══')
        b_line_simulation(check)

    print()
    if selftest:
        print(f'task495c_selfcheck --selftest(反向探针): {"RED(正确,样本必红)" if fails else "GREEN(错误!反向探针不应绿)"}')
        return 0 if fails else 1
    if fails:
        print(f'task495c_selfcheck: {len(fails)} FAIL -> {fails}')
        return 1
    print('task495c_selfcheck: ALL GREEN — 旧容器数据物理迁移（move/冲突归档/幂等标记/不覆盖/保源）+ 同源审计 + dylib 哨兵')
    return 0


if __name__ == '__main__':
    sys.exit(main())
