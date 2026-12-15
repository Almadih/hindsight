// Submit URLs to IndexNow for hindsight.almadih.dev.
// Run: node scripts/submit-indexnow.mts [--dry-run] [--skip-live-key-check] [--sitemap <path>] [url ...]
import { readFile } from 'node:fs/promises';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const HOST = 'hindsight.almadih.dev';
const BASE_URL = 'https://hindsight.almadih.dev';
const INDEXNOW_ENDPOINT = 'https://api.indexnow.org/IndexNow';
const DEFAULT_KEY = 'ac4f8523c6e9adec0a693b00ef093978';
const FETCH_TIMEOUT_MS = 15_000;

interface CliOptions {
  dryRun: boolean;
  skipLiveKeyCheck: boolean;
  sitemap?: string;
  urls: string[];
}

interface IndexNowPayload {
  host: string;
  key: string;
  keyLocation: string;
  urlList: string[];
}

function parseArgs(argv: string[]): CliOptions {
  let dryRun = false;
  let skipLiveKeyCheck = false;
  let sitemap: string | undefined;
  const urls: string[] = [];

  for (let i = 0; i < argv.length; i++) {
    const arg = argv[i];
    if (arg === '--dry-run') {
      dryRun = true;
    } else if (arg === '--skip-live-key-check') {
      skipLiveKeyCheck = true;
    } else if (arg === '--sitemap') {
      const value = argv[i + 1];
      if (!value || value.startsWith('-')) {
        throw new Error('Missing value for --sitemap');
      }
      sitemap = value;
      i++;
    } else if (arg.startsWith('--sitemap=')) {
      const value = arg.slice('--sitemap='.length);
      if (!value) {
        throw new Error('Missing value for --sitemap');
      }
      sitemap = value;
    } else if (arg.startsWith('-')) {
      throw new Error(`Unknown flag: ${arg}`);
    } else {
      urls.push(arg);
    }
  }

  return { dryRun, skipLiveKeyCheck, sitemap, urls };
}

const NAMED_XML_ENTITIES: Record<string, string> = {
  '&lt;': '<',
  '&gt;': '>',
  '&quot;': '"',
  '&apos;': "'",
  '&amp;': '&',
};

function decodeXmlEntities(value: string): string {
  return value.replace(
    /&(?:lt|gt|quot|apos|amp);|&#(\d+);|&#x([0-9a-fA-F]+);/g,
    (match, dec: string | undefined, hex: string | undefined) => {
      if (dec !== undefined) {
        const codePoint = Number.parseInt(dec, 10);
        return codePoint <= 0x10ffff ? String.fromCodePoint(codePoint) : match;
      }
      if (hex !== undefined) {
        const codePoint = Number.parseInt(hex, 16);
        return codePoint <= 0x10ffff ? String.fromCodePoint(codePoint) : match;
      }
      return NAMED_XML_ENTITIES[match] ?? match;
    },
  );
}

function validateUrls(urls: string[]): string[] {
  const seen = new Set<string>();
  const validated: string[] = [];

  for (const raw of urls) {
    const url = raw.trim();
    let parsed: URL;
    try {
      parsed = new URL(url);
    } catch {
      throw new Error(`Invalid URL "${url}": not a valid URL`);
    }
    if (parsed.username || parsed.password) {
      throw new Error(`Invalid URL "${url}": credentials are not allowed`);
    }
    if (parsed.origin !== BASE_URL) {
      throw new Error(`Invalid URL "${url}": origin must be ${BASE_URL}`);
    }
    if (!seen.has(url)) {
      seen.add(url);
      validated.push(url);
    }
  }

  return validated;
}

function extractSitemapUrls(xml: string, source: string): string[] {
  const matches = xml.matchAll(/<loc>([\s\S]*?)<\/loc>/gi);
  const extracted: string[] = [];

  for (const match of matches) {
    const rawLoc = decodeXmlEntities(match[1].trim());
    if (rawLoc) {
      extracted.push(rawLoc);
    }
  }

  const urls = validateUrls(extracted);
  if (urls.length === 0) {
    throw new Error(`No <loc> URLs found in ${source}`);
  }

  return urls;
}

async function readSitemapUrls(sitemapPath: string): Promise<string[]> {
  const resolvedPath = path.resolve(sitemapPath);
  let xml: string;
  try {
    xml = await readFile(resolvedPath, 'utf8');
  } catch (err) {
    const message = err instanceof Error ? err.message : String(err);
    throw new Error(`Failed to read sitemap at ${resolvedPath}: ${message}`);
  }
  return extractSitemapUrls(xml, resolvedPath);
}

async function fetchSitemapUrls(): Promise<string[]> {
  const sitemapUrl = `${BASE_URL}/sitemap.xml`;
  const res = await fetch(sitemapUrl, { signal: AbortSignal.timeout(FETCH_TIMEOUT_MS) });
  if (!res.ok) {
    throw new Error(`Failed to fetch sitemap at ${sitemapUrl}: HTTP ${res.status}`);
  }

  const xml = await res.text();
  return extractSitemapUrls(xml, sitemapUrl);
}

async function verifyLocalKeyFile(key: string): Promise<void> {
  const scriptDir = path.dirname(fileURLToPath(import.meta.url));
  const keyFilePath = path.resolve(scriptDir, '..', 'public', `${key}.txt`);

  let content: string;
  try {
    content = await readFile(keyFilePath, 'utf8');
  } catch (err) {
    const message = err instanceof Error ? err.message : String(err);
    throw new Error(`Local key file missing or unreadable at ${keyFilePath}: ${message}`);
  }

  if (content.trim() !== key) {
    throw new Error(
      `Local key file mismatch at ${keyFilePath}: expected "${key}", found "${content.trim()}"`,
    );
  }
}

async function verifyLiveKeyFile(key: string, keyLocation: string): Promise<void> {
  const res = await fetch(keyLocation, { signal: AbortSignal.timeout(FETCH_TIMEOUT_MS) });
  if (res.status !== 200) {
    throw new Error(
      `Live key verification failed (${keyLocation} returned HTTP ${res.status}). Deploy public/${key}.txt to ${HOST} first, or pass --skip-live-key-check to bypass.`,
    );
  }

  const body = (await res.text()).trim();
  if (body !== key) {
    throw new Error(
      `Live key verification failed (${keyLocation} body mismatch). Deploy public/${key}.txt to ${HOST} first.`,
    );
  }
}

async function main(): Promise<void> {
  const options = parseArgs(process.argv.slice(2));
  const key = (process.env.INDEXNOW_KEY || DEFAULT_KEY).trim();
  if (!key) {
    throw new Error('INDEXNOW_KEY cannot be empty');
  }

  const keyLocation = `${BASE_URL}/${key}.txt`;
  const urlList =
    options.urls.length > 0
      ? validateUrls(options.urls)
      : options.sitemap
        ? await readSitemapUrls(options.sitemap)
        : await fetchSitemapUrls();

  const payload: IndexNowPayload = {
    host: HOST,
    key,
    keyLocation,
    urlList,
  };

  if (options.dryRun) {
    await verifyLocalKeyFile(key);
    console.log(JSON.stringify(payload, null, 2));
    return;
  }

  if (options.skipLiveKeyCheck) {
    await verifyLocalKeyFile(key);
  } else {
    await verifyLiveKeyFile(key, keyLocation);
  }

  const res = await fetch(INDEXNOW_ENDPOINT, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json; charset=utf-8',
    },
    body: JSON.stringify(payload),
    signal: AbortSignal.timeout(FETCH_TIMEOUT_MS),
  });

  const responseText = await res.text();
  console.log(`HTTP ${res.status}${responseText ? `\n${responseText}` : ''}`);

  if (res.status !== 200 && res.status !== 202) {
    process.exitCode = 1;
  }
}

main().catch((err) => {
  console.error(err instanceof Error ? err.message : String(err));
  process.exit(1);
});
