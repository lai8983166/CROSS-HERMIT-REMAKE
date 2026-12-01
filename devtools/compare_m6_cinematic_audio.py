"""Compare original/Godot loopback and compressed movie audio with original MP3s.

Run verify_m6_cinematic_audio.gd first. The work directory contains its disposable
PCM clips. The capture directory contains original guest recordings and metadata.
No raw audio is included in the resulting report.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess
import numpy as np
from scipy.signal import correlate, resample_poly
from math import gcd

RATE = 4000
ROOT = Path(__file__).resolve().parents[1]


def digest(path):
    with path.open('rb') as stream:
        return hashlib.file_digest(stream, 'sha256').hexdigest() if hasattr(hashlib, 'file_digest') else hashlib.sha256(stream.read()).hexdigest()


def match(needle, recordings, begin=0.0, end=None):
    """Sliding zero-mean Pearson coefficient; compare the next independent window."""
    pos = max(0, round(begin * RATE))
    y = recordings[pos:None if end is None else round(end * RATE)]
    x = needle - np.mean(needle)
    if len(y) < len(x) or not np.any(x):
        raise ValueError('empty or silent reference window')
    sums = np.r_[0., np.cumsum(y, dtype=float)]
    powers = np.r_[0., np.cumsum(y*y, dtype=float)]
    size = len(x)
    energies = powers[size:] - powers[:-size] - (sums[size:]-sums[:-size])**2 / size
    peaks = correlate(y, x, mode='valid', method='fft') / np.sqrt(np.maximum(energies * np.dot(x,x), 1e-16))
    best = int(np.argmax(peaks))
    value = float(peaks[best])
    peaks[max(0,best-size):min(len(peaks),best+size+1)] = -1
    return {'match_s':round((pos+best)/RATE,5), 'r':round(value,5),
            'runner_up_r':round(float(np.max(peaks)),5) if np.max(peaks)>-1 else None}


def loud_window(samples, seconds=1.0):
    n = min(len(samples), round(seconds*RATE))
    energy = np.r_[0., np.cumsum(samples*samples)]
    start = int(np.argmax(energy[n:]-energy[:-n]))
    return start, samples[start:start+n]


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument('--data', type=Path, required=True)
    ap.add_argument('--capture', type=Path, required=True)
    ap.add_argument('--work', type=Path, required=True)
    ap.add_argument('--ffmpeg', required=True)
    ap.add_argument('--output', type=Path, required=True)
    ap.add_argument('--native', nargs='+', choices=['opening','ending'], default=['opening','ending'])
    args = ap.parse_args()

    def decode(path):
        executable = [args.ffmpeg]
        if os.name == 'nt' and args.ffmpeg.startswith('/mnt/'):
            executable = ['wsl.exe','--exec',args.ffmpeg]
            absolute = path.resolve().as_posix()
            path = '/mnt/'+absolute[0].lower()+absolute[2:]
        output = subprocess.check_output([*executable,'-hide_banner','-loglevel','error','-i',str(path),
                                          '-vn','-ac','1','-ar',str(RATE),'-f','f32le','pipe:1'])
        return np.frombuffer(output,dtype='<f4').astype(float)

    godot = json.loads((args.work/'godot.json').read_bytes())
    rate = int(godot['rate'])
    report = {'method':'Mono 4 kHz, sliding zero-mean Pearson correlation. Runner-up excludes a full reference length around the best match.',
              'godot_mix_rate':rate, 'godot':[], 'native':{}, 'encoded':{}}
    refs = {}
    for clip in godot['clips']:
        path = args.data/clip['path']
        if clip['path'] not in refs:
            refs[clip['path']] = decode(path)
        ref = refs[clip['path']]
        assert digest(path) == clip['track_sha256'] and not clip['discarded']
        raw = np.fromfile(args.work/(clip['label']+'.s16'),'<i2').astype(float)/32768
        mix = resample_poly(raw,RATE//gcd(rate,RATE),rate//gcd(rate,RATE))
        # Discard the bus's first 100 ms after seeking/starting playback.
        offset, window = loud_window(mix[round(.1*RATE):])
        area = (43,50) if clip['frame'] == -1 else (0,None)
        measured = match(window,ref,*area)
        report['godot'].append({**clip,'mix_offset_s':round(.1+offset/RATE,5),**measured})
        if measured['r'] < .90: raise ValueError(('Godot PCM did not match', clip['label'], measured))

    for label, title, marks in [('opfull','opening',[7,43,89,131,179,219,257]),
                                ('edtitle','ending',[7,43,89,131,179,219,275,312])]:
        if title not in args.native: continue
        events = json.loads((args.capture/(label+'.json')).read_bytes())
        assert events[-1]['kind']=='complete'
        wav = args.capture/(label+'.wav')
        if wav.is_file():
            assert wav.stat().st_size==events[-1]['audio_bytes']
        else:
            manifest = json.loads((args.capture/(label+'-loopback.json')).read_bytes())
            wav = args.capture/manifest['lossless_flac']
            assert manifest['original_bytes']==events[-1]['audio_bytes']
            assert digest(wav)==manifest['flac_sha256']
        bias = next(e['epoch'] for e in events if e['kind']=='scene' and e['state'][2]==0) - next(e['epoch'] for e in events if e['kind']=='audio-start')
        capture = decode(wav)
        music = refs['SOUND/BGM/'+title.upper()+'.MP3']
        entry = {'file':wav.name,'sha256':digest(wav),'duration_s':round(len(capture)/RATE,3),'music_windows':[]}
        for t in marks:
            if len(music)<(t+2)*RATE: continue
            result = match(music[t*RATE:(t+2)*RATE],capture,max(0,t+bias-40),min(len(capture)/RATE,t+bias+45))
            entry['music_windows'].append({'source_s':t,**result})
        if title == 'ending':
            clock_file = args.capture/(label+'.times')
            clock = np.loadtxt(clock_file if clock_file.exists() else clock_file.with_suffix('.times.gz'))
            epochs = clock[:,0] - clock[:,1] + clock[:,2]
            adc_gaps = np.diff(clock[:,2])-clock[:-1,3]/48000
            samples_before = np.r_[0.,np.cumsum(clock[:-1,3])]
            starts = json.loads((args.capture/'edvoices.json').read_bytes())['voices']
            entry['loopback_clock'] = {'buffers':len(clock),'frames':int(np.sum(clock[:,3])),
                'nonzero_status':int(np.sum(clock[:,4]!=0)), 'net_gap_s':round(float(adc_gaps.sum()),5),
                'max_gap_s':round(float(adc_gaps.max()),5),'gaps_over_25ms':int(np.sum(adc_gaps>.025))}
            start_epoch = next(e['epoch'] for e in events if e['kind']=='scene' and e['state'][2]==0)
            scene = (epochs[:-1]>=start_epoch)
            entry['loopback_clock'].update(scene_net_gap_s=round(float(adc_gaps[scene].sum()),5),
                scene_gaps_over_25ms=int(np.sum(adc_gaps[scene]>.025)))
            entry['voice_windows'] = []
            for clip in godot['clips']:
                if clip['frame'] < 0: continue
                offset, window = loud_window(refs[clip['path']],1.25)
                result = match(window,capture)
                start = starts[len(entry['voice_windows'])]
                assert start['before']==clip['frame']+1 and start['after']==start['before']
                nearest = int(np.argmin(np.abs(epochs-start['epoch'])))
                expected_pcm = samples_before[nearest]/48000 + start['epoch'] - epochs[nearest]
                voice_end = start['epoch']+len(refs[clip['path']])/RATE
                inside = (epochs[:-1]>=start['epoch']) & (epochs[:-1]<voice_end)
                segment = { 'native_tick':start['before'],'native_epoch':start['epoch'],
                            'anchor_error_ms':round((result['match_s']-offset/RATE-expected_pcm)*1000,2),
                            'gaps_over_25ms_in_voice':int(np.sum(adc_gaps[inside]>.025))}
                entry['voice_windows'].append({**segment,'path':clip['path'],'event_frame':clip['frame'],
                                               'source_offset_s':offset/RATE,**result})
        report['native'][title] = entry
        ogv = args.capture/'MOVIE'/(title.upper()+'.OGV')
        if ogv.exists():
            mixed = decode(ogv)
            windows = [{'source_s':t,**match(music[t*RATE:(t+2)*RATE],mixed,max(0,t-3),t+5)}
                       for t in marks if len(music)>=(t+2)*RATE and len(mixed)>=(t+5)*RATE]
            report['encoded'][title] = {'sha256':digest(ogv),'music_windows':windows}
            if title == 'ending':
                embedded = []
                for line in entry['voice_windows']:
                    offset, window = loud_window(refs[line['path']],1.25)
                    expected = line['native_epoch']-start_epoch+offset/RATE
                    result = match(window,mixed,max(0,expected-1.0),expected+len(window)/RATE+1.0)
                    embedded.append({'path':line['path'],'source_offset_s':offset/RATE,**result,
                                     'relative_to_guest_branch_ms':round((result['match_s']-expected)*1000,2)})
                report['encoded'][title]['voice_windows'] = embedded
    report['scope'] = [
        'Godot values compare real mixed PCM on the headless Dummy bus against separately decoded original files; each clip also matched the installed MP3 bytes in memory.',
        'Native voice matches use the loudest 1.25 seconds of each original line against the entire guest loopback, then independently check the match against guest branch/ADC timestamps.',
        'Native music rows are independent two-second point samples. Low coefficients and non-unique peaks do not establish a match; they cannot certify uninterrupted playback between windows.',
        'Encoded movie streams are separate from native loopback. No physical speakers, listener ratings or absolute loudness calibration were used.'
    ]
    args.output.write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')


if __name__ == '__main__':
    main()
