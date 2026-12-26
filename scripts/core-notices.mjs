// Match the selected compiler's Core distribution, including installs where
// Moon's account/cache directory is separate from the active toolchain.
import {readFileSync} from 'node:fs';
import {homedir} from 'node:os';
import {join} from 'node:path';

const root = process.env.MOON_TOOLCHAIN_ROOT || process.env.MOON_HOME || join(homedir(),'.moon');
const read = name => readFileSync(join(root,'lib','core',name),'utf8').replaceAll('\r\n','\n');
export const coreLicense = read('LICENSE');
export const coreNotice = read('NOTICE');
