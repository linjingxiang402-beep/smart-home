#!/usr/bin/env python3
"""
CI 用：把 Xcode 工程里 App 这个 target 改成「手动签名」，指定证书和描述文件。
只改 App 自己，不影响 Capacitor 的 Swift 包（在命令行上直接传签名参数会连它们一起改，导致编译失败）。

用法: ios-manual-signing.py <project.pbxproj> <bundle_id> <team_id> <证书 SHA-1> <描述文件名称>
"""
import re
import sys

path, bundle_id, team_id, identity, profile = sys.argv[1:6]
text = open(path, encoding='utf-8').read()

pattern = re.compile(r'(buildSettings = \{)(.*?)(\n\t\t\t\};)', re.S)
changed = 0


def patch(m: re.Match) -> str:
    global changed
    body = m.group(2)
    if f'PRODUCT_BUNDLE_IDENTIFIER = {bundle_id};' not in body:
        return m.group(0)
    for key in ('CODE_SIGN_STYLE', 'DEVELOPMENT_TEAM', 'CODE_SIGN_IDENTITY', 'PROVISIONING_PROFILE_SPECIFIER'):
        body = re.sub(rf'\n\t+"?{key}(\[[^\]]*\])?"? = [^\n]*;', '', body)
    body += (
        '\n\t\t\t\tCODE_SIGN_STYLE = Manual;'
        f'\n\t\t\t\tDEVELOPMENT_TEAM = {team_id};'
        f'\n\t\t\t\tCODE_SIGN_IDENTITY = "{identity}";'
        f'\n\t\t\t\tPROVISIONING_PROFILE_SPECIFIER = "{profile}";'
    )
    changed += 1
    return m.group(1) + body + m.group(3)


text = pattern.sub(patch, text)
if changed == 0:
    sys.exit(f'没有找到 bundle id 为 {bundle_id} 的配置')
open(path, 'w', encoding='utf-8').write(text)
print(f'已修改 {changed} 个配置为手动签名')
