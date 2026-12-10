#!/usr/bin/env python3
"""Private deterministic helper fixture; never performs inference."""
import json, sys, pathlib, shutil
args = sys.argv[1:]
i = args.index('--library'); root = pathlib.Path(args[i+1]); del args[i:i+2]
root.mkdir(parents=True, exist_ok=True)
def emit(value): print(json.dumps(value))
def read(job): return json.loads((root / (job + '.json')).read_text())
cmd = args[0]
if cmd == 'models':
    emit([dict(id='flux2-klein', name='Fixture model', mediaKind='image', supportsInputImage=True, defaultWidth=256, defaultHeight=256, defaultFrames=1, defaultSteps=4, defaultGuidance=1)])
elif cmd == 'doctor': emit(dict(library=str(root), controlReady=True))
elif cmd == 'status': emit(read(args[1]))
elif cmd == 'generate':
    request = json.loads(pathlib.Path(args[2]).read_text()); job = request['id']
    if (root / (job + '.json')).exists(): sys.exit(1)
    count = root / 'submissions'; count.write_text(str(int(count.read_text())+1) if count.exists() else '1')
    status = dict(id=job, state='Queued', detail='Waiting for local engine')
    if 'inputImage' in request:
        output = root / (job + '.png'); shutil.copyfile(request['inputImage'], output)
        status.update(state='Queued' if request['prompt'] == 'Hold reference fixture' else 'Completed', detail='Fixture complete', output=str(output))
    (root / (job + '.json')).write_text(json.dumps(status)); emit(status)
elif cmd == 'cancel':
    status = read(args[1]); status.update(state='Cancelled', detail='Cancelled on Mac')
    (root / (args[1] + '.json')).write_text(json.dumps(status)); emit(status)
else: sys.exit(1)
