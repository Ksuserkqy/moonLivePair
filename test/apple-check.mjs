// Optional macOS 15+ check using Apple's frameworks as an independent reader.
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import { tmpdir } from 'node:os';

const temporary = fs.mkdtempDisposableSync(path.join(tmpdir(),'livepair-apple-'));
try {
  const binary = path.join(temporary.path, 'AppleCheck');
  const a = path.join(temporary.path,'original');
  const b = path.join(temporary.path,'copies');
  fs.mkdirSync(a);
  fs.mkdirSync(b);
  execFileSync('swiftc',['-module-cache-path',path.resolve('_build/swift-cache'),'test/AppleCheck.swift','-o',binary]);
  execFileSync(binary,[a],{stdio:'inherit'});
  fs.copyFileSync('fixtures/formats/synthetic.heic', path.join(a,'still.HEIC'));
  fs.copyFileSync(path.join(a,'still.HEIC'), path.join(b,'renamed.heic'));
  fs.copyFileSync(path.join(a,'direct.MOV'), path.join(b,'renamed.mov'));
  function audit(backup) {
    const stdout = execFileSync(process.execPath,['_build/js/release/build/livepair.js','--json',a,backup]);
    return JSON.parse(stdout).audit;
  }
  const exact = audit(b);
  assert.equal(exact.complete_byte_identical_pairs,1);
  assert.equal(exact.review,false);
  const reexport = audit('fixtures/original');
  assert.equal(reexport.original_pairs,1);
  assert.deepEqual(reexport.files.map(f => f.status),['bytes_changed','bytes_changed']);
  console.log('MoonBit recognized the Apple exports, rejected substitutions and confirmed renamed copies.');
} finally {
  temporary.remove();
}
