#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-only
"""add_spdx_headers.py —— 给本工程自有的源文件补 SPDX 许可头。

为什么需要它
------------
GPL-3.0 section 5(a) 要求衍生作品**显著标注**修改并给出日期。整仓库层面的
标注在 README 与 THIRD_PARTY_NOTICES.md 里已经有了，但逐文件标注（SPDX）
能让工具链（扫描器、依赖清单、包管理器）直接读出每个文件的许可，
不必靠猜"这文件是不是上游拷贝的"。

范围界定（重要，别乱扩）
------------------------
只处理**本工程自有**的源文件：

    entry/src/main/cpp/ohos/**        平台层
    entry/src/main/ets/**             ArkTS 界面层

**不碰** `entry/src/main/cpp/Core/**`：那是逐字节从上游搬来的拷贝，
CONTRIBUTING.md § 1.1 明令「上游文件零改动」，往里插一行注释就破坏了
"逐字节一致"这条可校验的不变式。上游文件的许可由仓库根的 LICENSE 覆盖
（上游本身就是 GPL-3.0-only），无需逐文件标注。

用法
----
    python3 tools/add_spdx_headers.py           # 补（幂等：已有 SPDX 的跳过）
    python3 tools/add_spdx_headers.py --check   # 只报缺哪些，不改
"""

import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.dirname(HERE)

SPDX_LINE = 'SPDX-License-Identifier: GPL-3.0-only'

# 头注释风格：ets 用 //，cpp 用 //
# ★ 行的分隔符**不能写死** —— 仓库里两种行尾都存在（CRLF 与 LF），
#   而 Python 的文本模式读写会把 CRLF 静默转成 LF：读的时候 universal newlines
#   吃掉 \r，写的时候 newline=None 又按 os.linesep 落盘 —— 一来一回，整个文件的
#   行尾就被改写了。git diff 随后把每一行都报成"改过"，真正的改动（两行
#   SPDX 头）被淹没在几百行噪声里。⇒ 必须按二进制读写，并按原文件行尾生成前缀。
CPP_PREFIX_LINES = ['// ' + SPDX_LINE, '//']
ETS_PREFIX_LINES = CPP_PREFIX_LINES

# 生成文件：由 tools/gen_fluent_icons.py 产出。生成器已改为输出 SPDX 头，
# 但仓库里这份文件的图标数据表与生成器不同步（表里有手工加的 Folder20 /
# Document20 与额外 import，重新生成会丢），所以**只提示、不改**，
# 避免误伤既有内容。文件本身已手工补上 SPDX 头。
GENERATED = {
    'entry/src/main/ets/common/FluentIcon.ets',
}

SKIP_DIRS = {'oh_modules', 'node_modules', 'build', '.git'}


def collect() -> list:
    """列出待处理的自有源文件（相对工程根）。"""
    roots = [
        ('entry/src/main/cpp/ohos', ('.cpp', '.h')),
        ('entry/src/main/ets', ('.ets',)),
    ]
    out = []
    for root, exts in roots:
        base = os.path.join(PROJ, root)
        for dirpath, dirnames, filenames in os.walk(base):
            dirnames[:] = [d for d in dirnames if d not in SKIP_DIRS]
            for name in sorted(filenames):
                if not name.endswith(exts):
                    continue
                rel = os.path.relpath(os.path.join(dirpath, name), PROJ)
                out.append(rel)
    return sorted(out)


def has_spdx(path: str) -> bool:
    with open(path, 'rb') as fh:
        head = fh.read(400)
    return SPDX_LINE.encode('utf-8') in head


def detect_eol(content: bytes) -> bytes:
    """返回该文件原本用的行尾符（b'\\r\\n' 或 b'\\n'）。

    判定依据：首个出现的换行符。若文件里根本没有换行（单行文件），按 \\n 处理。
    """
    idx = content.find(b'\n')
    if idx <= 0:
        return b'\n'
    if content[idx - 1:idx] == b'\r':
        return b'\r\n'
    return b'\n'


def prepend(path: str, prefix_lines: list) -> None:
    """在文件头插入前缀，**保持原行尾符**。

    ★ 全程二进制读写：文本模式会把 CRLF 静默改写成 LF（见上方说明）。
    """
    with open(path, 'rb') as fh:
        content = fh.read()
    eol = detect_eol(content)
    prefix = eol.join(line.encode('utf-8') for line in prefix_lines) + eol
    with open(path, 'wb') as fh:
        fh.write(prefix + content)


def main() -> int:
    check_only = '--check' in sys.argv[1:]

    missing = []
    generated_missing = []
    patched = 0

    for rel in collect():
        path = os.path.join(PROJ, rel)
        if has_spdx(path):
            continue
        if rel in GENERATED:
            generated_missing.append(rel)
            continue
        missing.append(rel)
        if not check_only:
            prepend(path, ETS_PREFIX_LINES)
            patched += 1

    if check_only:
        if missing:
            print('以下自有源文件缺少 SPDX 头（跑 `python3 tools/add_spdx_headers.py` 补齐）：')
            for rel in missing:
                print('  ' + rel)
            return 1
        print('SPDX 头检查通过')
    else:
        print('已补 SPDX 头：%d 个文件' % patched)

    if generated_missing:
        print('')
        print('以下文件由生成器产出，脚本不直接改（请改生成器）：')
        for rel in generated_missing:
            print('  ' + rel)
    return 0


if __name__ == '__main__':
    sys.exit(main())
