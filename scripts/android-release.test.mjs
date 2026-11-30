import assert from 'node:assert/strict';
import { mkdtempSync, existsSync, readFileSync, writeFileSync, rmSync } from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { test } from 'node:test';
import { prepareAndroidRelease, prepareFirebaseAndroid } from './android-release.mjs';
const encode = data => Buffer.from(JSON.stringify(data)).toString('base64');
function cleanup(dir) {
  assert.equal(path.dirname(path.resolve(dir)), path.resolve(os.tmpdir()));
  assert.ok(path.basename(dir).startsWith('thoxay-signing-'));
  rmSync(dir,{recursive:true,force:true});
}
function env(packageName = 'vn.thoxay.tho_xay_mobile') {
  return {
    FIREBASE_ANDROID_CONFIG_BASE64: encode({ project_info: {project_id:'qa'}, client:[{client_info:{android_client_info:{package_name:packageName}},api_key:[{current_key:'qa-client-key'}]}]}),
    ANDROID_SIGNING_CONFIG_BASE64: encode({keystoreBase64:Buffer.from('qa-keystore').toString('base64'), storePassword:'qa_password_123456',keyPassword:'qa_password_123456',keyAlias:'qa',sha256:'a'.repeat(64)}),
  };
}
test('missing CI settings fail before writing Android configuration', () => {
  const dir=mkdtempSync(path.join(os.tmpdir(),'thoxay-signing-'));
  try { assert.throws(()=>prepareAndroidRelease({},dir),/FIREBASE_ANDROID_CONFIG_BASE64/);assert.equal(existsSync(path.join(dir,'key.properties')),false); }
  finally { cleanup(dir); }
});
test('CI uses only client configuration and never writes signing material', () => {
  const dir=mkdtempSync(path.join(os.tmpdir(),'thoxay-signing-'));
  try {
    const input={FIREBASE_ANDROID_CONFIG_BASE64:env().FIREBASE_ANDROID_CONFIG_BASE64};
    assert.equal(prepareFirebaseAndroid(input,dir).packageName,'vn.thoxay.tho_xay_mobile');
    assert.ok(existsSync(path.join(dir,'app/google-services.json')));
    assert.equal(existsSync(path.join(dir,'key.properties')),false);
    assert.equal(existsSync(path.join(dir,'app/tho-xay-release.keystore')),false);
  } finally { cleanup(dir); }
});
test('wrong Android package and malformed secret fail without exposing secret contents', () => {
  assert.throws(()=>prepareAndroidRelease(env('wrong.package')),/does not match/);
  const input=env();input.ANDROID_SIGNING_CONFIG_BASE64=Buffer.from('PRIVATE_TEST_VALUE').toString('base64');
  assert.throws(()=>prepareAndroidRelease(input),error=>error.message==='Invalid Android signing configuration JSON.');
});
test('release preparation writes stable private settings and public certificate metadata idempotently', () => {
  const dir=mkdtempSync(path.join(os.tmpdir(),'thoxay-signing-'));
  try {
    const info=prepareAndroidRelease(env(),dir);
    assert.equal(info.sha256,'a'.repeat(64));
    assert.equal(readFileSync(path.join(dir,'app/tho-xay-release.keystore'),'utf8'),'qa-keystore');
    assert.match(readFileSync(path.join(dir,'key.properties'),'utf8'),/storeFile=app\/tho-xay-release.keystore/);
    assert.doesNotMatch(readFileSync(path.join(dir,'.release-certificate.json'),'utf8'),/qa_password/);
    assert.deepEqual(prepareAndroidRelease(env(),dir),info);
    writeFileSync(path.join(dir,'app/tho-xay-release.keystore'),'existing-key');
    assert.throws(()=>prepareAndroidRelease(env(),dir),/differs/);
    assert.equal(readFileSync(path.join(dir,'app/tho-xay-release.keystore'),'utf8'),'existing-key');
  } finally { cleanup(dir); }
});
