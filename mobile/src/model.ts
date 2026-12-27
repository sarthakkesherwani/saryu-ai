import { Platform } from 'react-native';
import { initLlama } from 'llama.rn';
import ReactNativeBlobUtil from 'react-native-blob-util';

const MODEL_ID = '69a2f5f8ef408247323ee8f4';
const MODEL_REVISION = 'f6d5376be1edb4d416d56da11e5397a961aca8ae';
const MODEL_SHA256 = 'aaf42c8b7c3cab2bf3d69c355048d4a0ee9973d48f16c731c0520ee914699223';
const MODEL_FILE = 'Saryu-AI-2B-Q4_K_M.gguf';
const EXPECTED_MINIMUM_BYTES = 1_000_000_000;

const { fs } = ReactNativeBlobUtil;
export const modelPath = `${fs.dirs.DocumentDir}/${MODEL_FILE}`;
const partialPath = `${modelPath}.part`;

export type ModelProgress = {
  percent: number;
  receivedBytes: number;
  totalBytes: number;
};

export type ChatMessage = {
  role: 'user' | 'assistant';
  content: string;
};

type CatalogEntry = { _id?: string; id?: string };
type ModelRevision = {
  sha?: string;
  siblings?: Array<{ rfilename?: string }>;
};

async function resolveModelUrl(): Promise<string> {
  const catalogResponse = await fetch(
    'https://huggingface.co/api/models?author=unsloth&search=2B-GGUF&limit=1000',
  );
  if (!catalogResponse.ok) throw new Error('Could not find the model download. Try again when online.');
  const catalog = (await catalogResponse.json()) as CatalogEntry[];
  const repository = catalog.find((entry) => entry._id === MODEL_ID)?.id;
  if (!repository || !/^[\w.-]+\/[\w.-]+$/.test(repository)) {
    throw new Error('The pinned Saryu model source could not be verified.');
  }

  const revisionResponse = await fetch(
    `https://huggingface.co/api/models/${repository}/revision/${MODEL_REVISION}`,
  );
  if (!revisionResponse.ok) throw new Error('The pinned Saryu model version is unavailable.');
  const revision = (await revisionResponse.json()) as ModelRevision;
  const files = (revision.siblings ?? [])
    .map((file) => file.rfilename)
    .filter((name): name is string => !!name && name.endsWith('-Q4_K_M.gguf'));
  if (revision.sha !== MODEL_REVISION || files.length !== 1) {
    throw new Error('The model source did not match the pinned version.');
  }

  return `https://huggingface.co/${repository}/resolve/${MODEL_REVISION}/${encodeURIComponent(files[0])}`;
}

export async function findInstalledModel(): Promise<boolean> {
  if (!(await fs.exists(modelPath))) return false;
  const stat = await fs.stat(modelPath);
  return Number(stat.size) >= EXPECTED_MINIMUM_BYTES;
}

export async function downloadModel(onProgress: (progress: ModelProgress) => void): Promise<void> {
  const url = await resolveModelUrl();
  if (await fs.exists(partialPath)) await fs.unlink(partialPath);

  try {
    const download = ReactNativeBlobUtil.config({ path: partialPath, timeout: 120_000 }).fetch('GET', url);
    download.progress((received, total) => {
      const totalBytes = Math.max(0, Number(total));
      const receivedBytes = Number(received);
      onProgress({
        percent: totalBytes ? Math.min(100, (receivedBytes / totalBytes) * 100) : 0,
        receivedBytes,
        totalBytes,
      });
    });
    const result = await download;
    const status = result.info().status;
    if (!result.ok || status < 200 || status >= 300) {
      await result.flush();
      throw new Error(`Download ended with status ${status}.`);
    }
    const stat = await fs.stat(partialPath);
    if (Number(stat.size) < EXPECTED_MINIMUM_BYTES) {
      throw new Error('The downloaded model was incomplete. Check the connection and retry.');
    }
    const digest = await fs.hash(partialPath, 'sha256');
    if (digest.toLowerCase() !== MODEL_SHA256) {
      throw new Error('The model checksum did not match. Remove the download and retry.');
    }
    if (await fs.exists(modelPath)) await fs.unlink(modelPath);
    await fs.mv(partialPath, modelPath);
  } catch (error) {
    if (await fs.exists(partialPath)) await fs.unlink(partialPath);
    throw error;
  }
}

export async function loadLocalModel() {
  if (!(await findInstalledModel())) throw new Error('Download the offline model first.');
  return initLlama({
    model: modelPath,
    n_ctx: 2048,
    n_batch: 128,
    n_gpu_layers: Platform.OS === 'ios' ? 99 : 0,
    use_mlock: false,
  });
}

export const SARYU_SYSTEM_PROMPT =
  'You are Saryu AI, a friendly study and coding assistant running offline on this phone. ' +
  'Introduce yourself as Saryu AI when asked your name. Answer in the language of the question. ' +
  'Use short, clear explanations for a school student. Give only the result for simple arithmetic ' +
  'unless steps are requested. For other maths, show the key steps and check the answer. ' +
  'For programming, give working code in a fenced block with a language name. Use Python by default. ' +
  'For a browser game, write a complete self-contained HTML document with inline CSS and JavaScript. ' +
  'Say when unsure. You have no live web access. Respond only to the latest user request.';

export async function answer(
  context: Awaited<ReturnType<typeof initLlama>>,
  history: ChatMessage[],
  mode: 'Study' | 'Quiz' | 'Hints' | 'Code',
  onToken: (text: string) => void,
): Promise<string> {
  const instructions: Record<typeof mode, string> = {
    Study: ' Explain directly, clearly, and at an age-appropriate level.',
    Quiz:
      ' Run an interactive quiz. Ask exactly one clear question at a time, wait for the student response, then check it and continue with one new question.',
    Hints:
      ' Give one useful hint at a time. Do not reveal the final answer unless the student asks for it.',
    Code:
      ' Act as a patient beginner coding tutor. Prefer short, working code with a language tag. For browser games, return a complete self-contained HTML file.',
  };
  const safeText = (text: string) => text.replace(/<\|/g, '< |').replace(/\0/g, '');
  const system = SARYU_SYSTEM_PROMPT + instructions[mode];
  const turns = history.slice(-10);
  const buildPrompt = () =>
    `<|im_start|>system\n${system}<|im_end|>\n` +
    turns.map((message) => `<|im_start|>${message.role}\n${safeText(message.content)}<|im_end|>\n`).join('') +
    '<|im_start|>assistant\n<think>\n\n</think>\n\n';
  let prompt = buildPrompt();
  let count = (await context.tokenize(prompt)).tokens.length;
  const promptLimit = mode === 'Code' ? 1150 : 1450;
  while (count > promptLimit && turns.length > 1) {
    turns.shift();
    if (turns[0]?.role === 'assistant') turns.shift();
    prompt = buildPrompt();
    count = (await context.tokenize(prompt)).tokens.length;
  }
  if (count > promptLimit) throw new Error('This message is too long for the phone model. Shorten it and try again.');
  const result = await context.completion(
    {
      prompt,
      n_predict: mode === 'Code' ? 800 : 350,
      temperature: 0.45,
      top_p: 0.83,
      stop: ['<|im_end|>', '<|end_of_turn|>', '<|endoftext|>'],
    },
    (event) => onToken(event.token),
  );
  return result.text.trim();
}
