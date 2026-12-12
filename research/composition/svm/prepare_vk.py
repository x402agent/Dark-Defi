"""Convert disposable snarkjs VK to groth16-solana encoding."""
import json
import sys
from pathlib import Path


def limb(value):
    return int(value).to_bytes(32, 'big')


def g1(point):
    return limb(point[0]) + limb(point[1])


def g2(point):
    return b''.join(limb(value) for pair in point[:2] for value in reversed(pair))


def array(data):
    return '[' + ','.join(str(b) for b in data) + ']'


if __name__ == '__main__':
    vk = json.loads(Path(sys.argv[1]).read_text())
    assert vk['protocol'] == 'groth16' and vk['curve'] == 'bn128' and vk['nPublic'] in (7, 8, 12)
    assert len(vk['IC']) == vk['nPublic'] + 1
    rows = ','.join(array(g1(g)) for g in vk['IC'])
    name = 'UNSHIELD_KEY' if vk['nPublic'] == 8 else 'KEY'
    code = f'const {name}: Groth16Verifyingkey = Groth16Verifyingkey {{nr_pubinputs: ' + str(vk['nPublic']) + ','
    for name, p in [('vk_alpha_g1', g1(vk['vk_alpha_1'])), ('vk_beta_g2', g2(vk['vk_beta_2'])),
                    ('vk_gamme_g2', g2(vk['vk_gamma_2'])), ('vk_delta_g2', g2(vk['vk_delta_2']))]:
        code += f'{name}: {array(p)},'
    Path(sys.argv[2]).write_text(code + f'vk_ic: &[{rows}]' + '};\n')
