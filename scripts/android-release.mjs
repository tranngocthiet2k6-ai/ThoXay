import { execFileSync } from 'node:child_process';
import { existsSync, mkdirSync, readFileSync, readdirSync, writeFileSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const defaultAndroid = fileURLToPath(new URL('../mobile_app/android/', import.meta.url));
function decode(value, label) {
  if (!value || !/^[A-Za-z0-9+/]+={0,2}$/.test(value) || value.length % 4 !== 0) throw new Error(`Missing or invalid ${label}.`);
  const data = Buffer.from(value, 'base64');
  if (!data.length || data.toString('base64') !== value) throw new Error(`Invalid ${label}.`);
  return data;
}
function parse(data, label) {
  try { return JSON.parse(data.toString('utf8')); } catch { throw new Error(`Invalid ${label} JSON.`); }
}
function writePreserving(file, data) {
  const bytes = Buffer.isBuffer(data) ? data : Buffer.from(data);
  if (existsSync(file)) {
    if (!readFileSync(file).equals(bytes)) throw new Error(`Existing ${path.basename(file)} differs; preserve it before changing release configuration.`);
    return;
  }
  writeFileSync(file, bytes, { mode: 0o600, flag: 'wx' });
}

function firebaseConfig(env) {
  const bytes = decode(env.FIREBASE_ANDROID_CONFIG_BASE64, 'FIREBASE_ANDROID_CONFIG_BASE64');
  const config = parse(bytes, 'Firebase configuration');
  const packageName = 'vn.thoxay.tho_xay_mobile';
  const client = config?.client?.find(c => c.client_info?.android_client_info?.package_name === packageName);
  if (!config?.project_info?.project_id || !client?.api_key?.[0]?.current_key) throw new Error('Firebase configuration does not match the Android package.');
  return { bytes, projectId: config.project_info.project_id, packageName };
}

/** Public Android client configuration only. CI never receives a signing key. */
export function prepareFirebaseAndroid(env, android = defaultAndroid) {
  const config = firebaseConfig(env);
  mkdirSync(path.join(android, 'app'), { recursive: true });
  writePreserving(path.join(android, 'app/google-services.json'), config.bytes);
  return { projectId: config.projectId, packageName: config.packageName };
}

/** Local signing setup; the private configuration stays on the signing machine. */
export function prepareAndroidRelease(env, android = defaultAndroid) {
  const firebaseBytes = decode(env.FIREBASE_ANDROID_CONFIG_BASE64, 'FIREBASE_ANDROID_CONFIG_BASE64');
  const firebase = parse(firebaseBytes, 'Firebase configuration');
  const signing = parse(decode(env.ANDROID_SIGNING_CONFIG_BASE64, 'ANDROID_SIGNING_CONFIG_BASE64'), 'Android signing configuration');
  const packageName = 'vn.thoxay.tho_xay_mobile';
  const client = firebase.client?.find(c => c.client_info?.android_client_info?.package_name === packageName);
  if (!firebase.project_info?.project_id || !client?.api_key?.[0]?.current_key) throw new Error('Firebase configuration does not match the Android package.');
  if (!/^[A-Za-z0-9_-]{16,128}$/.test(signing.storePassword ?? '') || !/^[A-Za-z0-9_-]{16,128}$/.test(signing.keyPassword ?? '') || !/^[A-Za-z0-9_.-]+$/.test(signing.keyAlias ?? '') || !/^[a-f0-9]{64}$/i.test(signing.sha256 ?? '')) throw new Error('Invalid Android signing settings.');
  const keystore = decode(signing.keystoreBase64, 'release keystore');
  const publicInfo = { projectId: firebase.project_info.project_id, packageName, sha256: signing.sha256.toLowerCase() };
  const properties = `storeFile=app/tho-xay-release.keystore\nstoreType=PKCS12\nstorePassword=${signing.storePassword}\nkeyPassword=${signing.keyPassword}\nkeyAlias=${signing.keyAlias}\n`;
  mkdirSync(path.join(android, 'app'), { recursive: true });
  // Check every existing file before writing any input, to avoid partial replacement.
  const files = [
    [path.join(android, 'app/google-services.json'), firebaseBytes],
    [path.join(android, 'app/tho-xay-release.keystore'), keystore],
    [path.join(android, 'key.properties'), properties],
    [path.join(android, '.release-certificate.json'), `${JSON.stringify(publicInfo)}\n`],
  ];
  for (const [file, data] of files) if (existsSync(file) && !readFileSync(file).equals(Buffer.from(data))) throw new Error(`Existing ${path.basename(file)} differs; release configuration was not changed.`);
  for (const [file, data] of files) writePreserving(file, data);
  return publicInfo;
}

function buildTools(env) {
  const sdk = env.ANDROID_HOME || env.ANDROID_SDK_ROOT;
  if (!sdk) throw new Error('Android SDK is required to verify the APK signature.');
  const tools = path.join(sdk, 'build-tools');
  const version = readdirSync(tools).filter(v => existsSync(path.join(tools, v, 'lib/apksigner.jar'))).sort((a,b) => b.localeCompare(a, undefined, { numeric: true }))[0];
  if (!version) throw new Error('Android apksigner is unavailable.');
  return path.join(tools, version);
}

export function verifyAndroidRelease(env, android = defaultAndroid, apk = path.resolve(android, '../build/app/outputs/flutter-apk/ThoXay-Firebase.apk')) {
  const expected = JSON.parse(readFileSync(path.join(android, '.release-certificate.json'), 'utf8'));
  const output = execFileSync('java', ['-jar', path.join(buildTools(env), 'lib/apksigner.jar'), 'verify', '--print-certs', apk], { encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'] });
  const signers = [...output.matchAll(/Signer #\d+ certificate SHA-256 digest:\s*([a-f0-9]+)/gi)];
  if (signers.length !== 1 || signers[0][1].toLowerCase() !== expected.sha256) throw new Error('APK signing certificate does not match the configured Firebase fingerprint.');
  return expected;
}

export function signAndroidRelease(input, env, android = defaultAndroid) {
  if (!input || !existsSync(input)) throw new Error('Provide the downloaded unsigned APK to sign locally.');
  const properties = Object.fromEntries(readFileSync(path.join(android, 'key.properties'), 'utf8').trim().split(/\r?\n/).map(line => { const at=line.indexOf('='); return [line.slice(0,at),line.slice(at+1)]; }));
  if (!properties.storePassword || !properties.keyPassword || !properties.keyAlias) throw new Error('Local signing credentials are incomplete.');
  const tools = buildTools(env);
  const output = path.resolve(android, '../build/app/outputs/flutter-apk/ThoXay-Firebase.apk');
  mkdirSync(path.dirname(output), { recursive: true });
  const aligned = `${output}.aligned`;
  execFileSync(path.join(tools, process.platform === 'win32' ? 'zipalign.exe' : 'zipalign'), ['-P','16','-f','4',path.resolve(input),aligned], { stdio: ['ignore','pipe','pipe'] });
  execFileSync('java', ['-jar',path.join(tools,'lib/apksigner.jar'),'sign','--ks',path.resolve(android,properties.storeFile),'--ks-type',properties.storeType || 'PKCS12','--ks-key-alias',properties.keyAlias,'--ks-pass','env:THOXAY_APK_STORE_PASSWORD','--key-pass','env:THOXAY_APK_KEY_PASSWORD','--v4-signing-enabled','false','--out',output,aligned], {
    env:{...env,THOXAY_APK_STORE_PASSWORD:properties.storePassword,THOXAY_APK_KEY_PASSWORD:properties.keyPassword},stdio:['ignore','pipe','pipe'],
  });
  return { ...verifyAndroidRelease(env,android,output), apk:output };
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  try {
    const action = process.argv[2];
    const result = action === 'verify' ? verifyAndroidRelease(process.env) : action === 'sign' ? signAndroidRelease(process.argv[3],process.env) : action === 'prepare-firebase' ? prepareFirebaseAndroid(process.env) : prepareAndroidRelease(process.env);
    console.log(JSON.stringify(result)); // Public identifiers only; no signing credentials.
  } catch (error) { console.error(error.message); process.exitCode = 1; }
}
