"""Time the read-only snapshot CLI calls. No focus changes or window titles."""
import json
import statistics
import subprocess
import time
from concurrent.futures import ThreadPoolExecutor

WORKSPACES = ['list-workspaces', '--all', '--json', '--format',
              '%{workspace} %{workspace-is-focused} %{workspace-is-visible}']
WINDOWS = ['list-windows', '--all', '--json', '--format',
           '%{window-id} %{app-bundle-id} %{app-name} %{app-pid} %{workspace}']


def read(args):
    return subprocess.check_output(['aerospace', *args], timeout=5)


def command(args):
    return ' '.join(args[:-1]) + ' "' + args[-1] + '"'


def main():
    runs = {'parallel': [], 'eval': []}
    batch = ['eval', command(WORKSPACES) + '; echo -- __ICONZ__; ' + command(WINDOWS)]
    with ThreadPoolExecutor(2) as workers:
        for i in range(20):
            for name in (reversed(runs) if i % 2 else runs):
                start = time.monotonic()
                if name == 'eval':
                    output = read(batch).split(b'\n__ICONZ__\n')
                else:
                    output = list(workers.map(read, (WORKSPACES, WINDOWS)))
                runs[name].append(1000 * (time.monotonic() - start))
                if len(output) != 2 or not all(isinstance(json.loads(v), list) for v in output):
                    raise ValueError('Unexpected snapshot format')
    for name, samples in runs.items():
        print(f'{name}: median {statistics.median(samples):.2f} ms ({len(samples)} samples)')


if __name__ == '__main__':
    main()
