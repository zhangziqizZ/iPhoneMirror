#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-only
"""sync_license_files.py —— 把许可文本同步进 HAP 的 rawfile。

为什么需要它
------------
GPL-3.0 section 4 要求：**以目标代码形式分发时，必须附带许可证副本**。
本工程的 HAP 就是目标代码分发物，所以 LICENSE 与第三方声明必须打进包里。

但许可文本的**权威副本**在源码树里（根目录 LICENSE、third_party/ 下的各
第三方许可），而 rawfile 是 hvigor 的资源目录 —— 它只认自己目录下的实体
文件，不会去别处取。于是两者会漂移：改了根 LICENSE，忘了同步，包里就是旧的。

这个脚本把权威副本**复制**进 rawfile/licenses/，并支持 --check 模式
（只比对、不写入、漂移就非零退出），供 CI / 提交前自检使用。

权威副本对照表
--------------
    根 LICENSE                                     -> licenses/gpl-3.0.txt
    根 THIRD_PARTY_NOTICES.md                     -> licenses/third-party-notices.md
    cpp/third_party/openssl/LICENSE               -> licenses/openssl-apache-2.0.txt
    .../fdk-aac/NOTICE                            -> licenses/fdk-aac.txt
    .../airplayserver/LICENSE-airplayserver       -> licenses/airplayserver-mit.txt
    .../playfair/LICENSE.md                       -> licenses/playfair-gpl-3.0.txt
    tools/fluent-icons/LICENSE                    -> licenses/fluent-icons-mit.txt

★ rawfile 里的文件名一律**全小写**（含扩展名）：鸿蒙的资源名规范要求小写字母 +
  下划线，rawfile 虽然宽松，但保持小写可以彻底避开资源编译器的命名校验。

用法
----
    python3 tools/sync_license_files.py           # 写入（幂等）
    python3 tools/sync_license_files.py --check   # 只校验，有漂移则退出码 1
"""

import os
import shutil
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.dirname(HERE)
DEST_DIR = os.path.join(PROJ, 'entry', 'src', 'main', 'resources', 'rawfile', 'licenses')

# (权威副本相对工程根的路径, rawfile 里的文件名)
SOURCES = [
    ('LICENSE', 'gpl-3.0.txt'),
    ('THIRD_PARTY_NOTICES.md', 'third-party-notices.md'),
    ('entry/src/main/cpp/third_party/openssl/LICENSE', 'openssl-apache-2.0.txt'),
    ('entry/src/main/cpp/third_party/airplayserver/lib/lib/fdk-aac/NOTICE',
     'fdk-aac.txt'),
    ('entry/src/main/cpp/third_party/airplayserver/LICENSE-airplayserver',
     'airplayserver-mit.txt'),
    ('entry/src/main/cpp/third_party/airplayserver/lib/lib/playfair/LICENSE.md',
     'playfair-gpl-3.0.txt'),
    ('tools/fluent-icons/LICENSE', 'fluent-icons-mit.txt'),
]


def main() -> int:
    check_only = '--check' in sys.argv[1:]

    missing = [src for src, _ in SOURCES
               if not os.path.isfile(os.path.join(PROJ, src))]
    if missing:
        for src in missing:
            print('缺少权威副本: %s' % src)
        return 1

    if not check_only:
        os.makedirs(DEST_DIR, exist_ok=True)

    drifted = []
    for src, name in SOURCES:
        src_path = os.path.join(PROJ, src)
        dst_path = os.path.join(DEST_DIR, name)
        if check_only:
            if not os.path.isfile(dst_path):
                drifted.append('%s -> licenses/%s（目标缺失）' % (src, name))
                continue
            with open(src_path, 'rb') as fh:
                want = fh.read()
            with open(dst_path, 'rb') as fh:
                got = fh.read()
            if want != got:
                drifted.append('%s -> licenses/%s（内容不一致）' % (src, name))
            continue
        shutil.copyfile(src_path, dst_path)
        print('已同步 licenses/%s' % name)

    if drifted:
        print('')
        print('以下许可文本已漂移，请跑 `python3 tools/sync_license_files.py`：')
        for line in drifted:
            print('  ' + line)
        return 1

    if check_only:
        print('许可文本同步检查通过（%d 个文件）' % len(SOURCES))
    return 0


if __name__ == '__main__':
    sys.exit(main())
