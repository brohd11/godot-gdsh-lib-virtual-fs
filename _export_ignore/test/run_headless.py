#!/usr/bin/env python3
"""Run VirtualFS against just GDSh and its runtime dependency in a temporary project."""
import argparse
import re
import shutil
import subprocess
import tempfile
from pathlib import Path


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--godot', default='godot')
    parser.add_argument('--keep', action='store_true')
    parser.add_argument('--export', action='store_true', help='Also verify a PCK with binary scripts')
    args = parser.parse_args()
    repo = Path(__file__).resolve().parents[6]
    project = Path(tempfile.mkdtemp(prefix='virtual-fs-runtime-'))
    print(f'Isolated project: {project}', flush=True)
    try:
        core = Path('addons/_lib/gdsh_lib/virtual_fs/src')
        (project / core).mkdir(parents=True)
        for name in ['virtual_fs.gd', 'memory_virtual_fs.gd']:
            shutil.copy2(repo / core / name, project / core / name)
        (project / 'project.godot').write_text('config_version=5\n')
        (project / 'core_test.gd').write_text('''extends SceneTree
const Memory = preload("res://addons/_lib/gdsh_lib/virtual_fs/src/memory_virtual_fs.gd")
func _initialize():
    var fs = Memory.new()
    fs.add_file("/hello.txt", "core only")
    var ok = fs.read_text("/hello.txt").text == "core only"
    print("CORE WITHOUT GDSH: ", "PASS" if ok else "FAIL")
    quit(0 if ok else 1)
''')
        core_result = subprocess.run([args.godot, '--headless', '--path', str(project),
                                      '--log-file', str(project / 'core.log'), '--script', 'res://core_test.gd'],
                                     text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=30)
        print(core_result.stdout, flush=True)
        if core_result.returncode or 'SCRIPT ERROR:' in core_result.stdout:
            return 1
        for module in ['gdsh', 'util_r', 'gdsh_lib/virtual_fs']:
            relative = Path('addons/_lib') / module
            shutil.copytree(repo / relative, project / relative,
                            ignore=shutil.ignore_patterns('.git', '.godot', 'exports', '__pycache__'),
                            dirs_exist_ok=True)
        (project / 'project.godot').write_text('''config_version=5
[application]
config/name="VirtualFS tests"
[rendering]
renderer/rendering_method="gl_compatibility"
''')
        commands = [
            ['--editor', '--import', '--quit'],
            ['--script', 'res://addons/_lib/gdsh_lib/virtual_fs/_export_ignore/test/runtime_test.gd'],
        ]
        if args.export:
            (project / 'export_presets.cfg').write_text('''[preset.0]
name="Runtime"
platform="Linux"
runnable=true
export_filter="all_resources"
include_filter="*.gdsh,*.txt"
exclude_filter=""
script_export_mode=2
[preset.0.options]
binary_format/architecture="x86_64"
''')
            pack = project / 'runtime.pck'
            packed_run = project / 'packed_run'
            packed_run.mkdir()
            commands.extend([
                ['--export-pack', 'Runtime', str(pack)],
                ['--path', str(packed_run), '--main-pack', str(pack), '--script',
                 'res://addons/_lib/gdsh_lib/virtual_fs/_export_ignore/test/runtime_test.gd'],
            ])
        for index, tail in enumerate(commands):
            result = subprocess.run([args.godot, '--headless', '--path', str(project),
                                     '--log-file', str(project / f'run-{index}.log'), *tail],
                                    text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=90)
            output = re.sub(r'\x1b\[[0-9;]*m', '', result.stdout)
            print(output, flush=True)
            if result.returncode or 'SCRIPT ERROR:' in output or 'Parse Error:' in output:
                return 1
        return 0
    finally:
        if not args.keep:
            shutil.rmtree(project)


if __name__ == '__main__':
    raise SystemExit(main())
