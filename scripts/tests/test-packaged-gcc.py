# SPDX-FileCopyrightText: 2026 Chen Zhexuan
# SPDX-License-Identifier: MIT
"""Test a full Windows GCC release ZIP outside MSYS2. Never use the installed Emacs."""

import argparse
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import zipfile


JSON_REVISION = '4d770d31f732d50d3ec373865822fbe659e47c75'


def check(archive, json_repo, work):
    root = work / 'Relocated Emacs'
    with zipfile.ZipFile(archive) as bundle:
        bundle.extractall(root)
    git = shutil.which('git')
    if git is None:
        raise RuntimeError('Git for Windows is required for the local grammar fixture')
    home = work / 'home'
    temp = work / 'temp'
    home.mkdir()
    temp.mkdir()
    # Permit OS utilities and Git, but no external compilers, include paths or Emacs state.
    env = {k: v for k, v in os.environ.items() if k.upper() in
           {'SYSTEMROOT', 'WINDIR', 'SYSTEMDRIVE', 'COMSPEC', 'PATHEXT'}}
    system_bin = Path(os.environ['SystemRoot']) / 'System32'
    env.update(PATH=os.pathsep.join(map(str, (root / 'bin', system_bin, Path(git).parent))),
               HOME=str(home), USERPROFILE=str(home), APPDATA=str(home), LOCALAPPDATA=str(home),
               TMP=str(temp), TEMP=str(temp), GIT_CONFIG_NOSYSTEM='1')

    def run(program, *args, capture=False):
        return subprocess.run([program, *args], cwd=work, env=env, check=True,
                              stdout=subprocess.PIPE if capture else None, text=True).stdout

    cc, cxx = (root / 'bin' / (name + '.exe') for name in ('cc', 'c++'))
    (work / 'probe.c').write_text('#include <stdint.h>\nuint32_t answer(void) { return 42; }\n')
    (work / 'probe.cc').write_text('#include <cstdint>\n#include <cstdlib>\n#include <vector>\n'
                                  'extern "C" std::uint32_t answer();\n'
                                  'int main() { return std::vector<int>{42}[0] != answer(); }\n')
    run(cc, '-fPIC', '-c', '-I.', 'probe.c')
    run(cxx, 'probe.cc', 'probe.o', '-o', 'probe.exe')
    run(work / 'probe.exe')
    different_root = work / 'Explicit SDK'
    different_root.mkdir()
    for compiler in (cc, cxx):
        for args in (['--sysroot', str(different_root)], ['--sysroot=' + str(different_root)]):
            value = run(compiler, *args, '-print-sysroot', capture=True).strip()
            if not value or not Path(value).samefile(different_root):
                raise RuntimeError(f'{compiler.name} did not preserve the explicit sysroot: {value!r}')
    print('C, C++ and explicit sysroot passed.', flush=True)

    # Use a disposable checkout: the public Emacs installer builds in the grammar's src/.
    run(git, 'clone', '--quiet', '--no-checkout', json_repo.as_uri(), 'grammar')
    run(git, '-C', 'grammar', 'checkout', '--quiet', '--detach', JSON_REVISION)
    run(root / 'bin/emacs.exe', '--batch', '-Q', '--init-directory=' + str(home),
        '-l', Path(__file__).resolve().with_name('packaged-toolchain.el'))


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('archive', type=Path, help='full Windows GCC ZIP')
    parser.add_argument('json_repo', type=Path, help='tree-sitter-json checkout with the pinned revision')
    args = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix='emacs-toolchain-') as tmp:
        check(args.archive.resolve(), args.json_repo.resolve(), Path(tmp))
