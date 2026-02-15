#!/usr/bin/env node

import { appendFile, mkdir, readFile, writeFile } from "node:fs/promises";
import path from "node:path";
import { execFile } from "node:child_process";
import { promisify } from "node:util";

const execFileAsync = promisify(execFile);

const config = {
  repoCwd: process.env.TEAM_REPO_CWD || process.cwd(),
  teamFile: process.env.TEAM_FILE || path.join(process.cwd(), "TEAM.md"),
  stateFile:
    process.env.TEAM_STATE_FILE || path.join(process.cwd(), ".team", "state.json"),
  logDir: process.env.TEAM_LOG_DIR || path.join(process.cwd(), ".team", "logs"),
  intervalSeconds: Number(process.env.TEAM_INTERVAL_SECONDS || 300),
  claudeBin: process.env.CLAUDE_BIN || "claude",
  claudeAllowedTools: process.env.CLAUDE_ALLOWED_TOOLS || "Read,Edit,Bash",
  claudeModel: process.env.CLAUDE_MODEL || "",
  telegramToken: process.env.TEAM_TELEGRAM_TOKEN || "",
  telegramAllowedUserId: process.env.TEAM_TELEGRAM_ALLOWED_USER_ID || "",
};

const intervalMs = Math.max(30, config.intervalSeconds) * 1000;
const telegramEnabled =
  config.telegramToken.length > 0 || config.telegramAllowedUserId.length > 0;

if (telegramEnabled && (!config.telegramToken || !config.telegramAllowedUserId)) {
  throw new Error(
    "TEAM_TELEGRAM_TOKEN and TEAM_TELEGRAM_ALLOWED_USER_ID must both be set.",
  );
}

const defaultState = () => ({
  sessionId: "",
  paused: false,
  busy: false,
  forceRun: true,
  pendingDirectives: [],
  telegramOffset: 0,
  nextRunAtEpochMs: 0,
  lastRunAt: "",
  lastSummary: "",
  lastError: "",
  lastTelegramChatId: "",
});

let stopRequested = false;

process.on("SIGINT", () => {
  stopRequested = true;
});
process.on("SIGTERM", () => {
  stopRequested = true;
});

function nowIso() {
  return new Date().toISOString();
}

function sleep(ms) {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

async function ensureFile(filePath, initialContent) {
  try {
    await readFile(filePath, "utf8");
  } catch {
    await mkdir(path.dirname(filePath), { recursive: true });
    await writeFile(filePath, initialContent, "utf8");
  }
}

async function loadState() {
  try {
    const raw = await readFile(config.stateFile, "utf8");
    const parsed = JSON.parse(raw);
    return { ...defaultState(), ...parsed };
  } catch {
    return defaultState();
  }
}

async function saveState(state) {
  await mkdir(path.dirname(config.stateFile), { recursive: true });
  await writeFile(config.stateFile, JSON.stringify(state, null, 2), "utf8");
}

async function writeLog(eventType, data) {
  await mkdir(config.logDir, { recursive: true });
  const filename = `${Date.now()}-${eventType}.json`;
  const fullPath = path.join(config.logDir, filename);
  await writeFile(
    fullPath,
    JSON.stringify(
      {
        timestamp: nowIso(),
        eventType,
        data,
      },
      null,
      2,
    ),
    "utf8",
  );
}

function truncateForTelegram(text, max = 3900) {
  if (!text) {
    return "";
  }
  return text.length <= max ? text : `${text.slice(0, max)}\n\n...[truncated]`;
}

function extractSessionId(payload) {
  return (
    payload?.session_id ||
    payload?.sessionId ||
    payload?.session?.id ||
    payload?.metadata?.session_id ||
    ""
  );
}

function extractAssistantText(payload) {
  if (typeof payload?.result === "string") {
    return payload.result;
  }
  if (typeof payload?.output_text === "string") {
    return payload.output_text;
  }
  if (Array.isArray(payload?.result?.content)) {
    return payload.result.content
      .filter((chunk) => typeof chunk?.text === "string")
      .map((chunk) => chunk.text)
      .join("\n")
      .trim();
  }
  if (typeof payload?.message?.content === "string") {
    return payload.message.content;
  }
  return JSON.stringify(payload?.result ?? payload, null, 2);
}

function formatStatus(state) {
  const session =
    state.sessionId.length > 10
      ? `${state.sessionId.slice(0, 10)}...`
      : state.sessionId || "none";
  const pendingCount = state.pendingDirectives.length;
  return [
    "TEAM supervisor status",
    `paused: ${state.paused}`,
    `busy: ${state.busy}`,
    `session: ${session}`,
    `pending directives: ${pendingCount}`,
    `last run: ${state.lastRunAt || "never"}`,
    `last summary: ${state.lastSummary || "none"}`,
    `last error: ${state.lastError || "none"}`,
  ].join("\n");
}

function buildPrompt(teamText, state) {
  const directivesText =
    state.pendingDirectives.length > 0
      ? state.pendingDirectives.map((v, i) => `${i + 1}. ${v}`).join("\n")
      : "None.";

  return [
    "You are the implementation worker for a persistent Claude Code team.",
    "Treat TEAM.md as the team's bible and holy relic.",
    "No placeholders, no fantasy output, no fake completion claims.",
    "",
    `Timestamp: ${nowIso()}`,
    `Repo path: ${config.repoCwd}`,
    "",
    "TEAM.md contents:",
    teamText,
    "",
    "New operator directives since last run:",
    directivesText,
    "",
    `Last run summary: ${state.lastSummary || "None."}`,
    "",
    "Run a single focused iteration:",
    "1. Pick the highest-impact next step implied by TEAM.md + directives.",
    "2. Implement concrete repository changes now.",
    "3. Run relevant verification commands.",
    "4. Return concise structured text:",
    "SUMMARY:",
    "CHANGES:",
    "TESTS:",
    "BLOCKERS:",
    "NEXT:",
  ].join("\n");
}

async function runClaudeIteration(state) {
  const teamText = await readFile(config.teamFile, "utf8");
  const prompt = buildPrompt(teamText, state);
  const args = [
    "-p",
    prompt,
    "--output-format",
    "json",
    "--allowedTools",
    config.claudeAllowedTools,
  ];

  if (config.claudeModel) {
    args.push("--model", config.claudeModel);
  }
  if (state.sessionId) {
    args.push("--resume", state.sessionId);
  }

  const { stdout, stderr } = await execFileAsync(config.claudeBin, args, {
    cwd: config.repoCwd,
    maxBuffer: 20 * 1024 * 1024,
  });

  const output = stdout?.trim() || stderr?.trim();
  let payload;
  try {
    payload = JSON.parse(output);
  } catch {
    payload = {
      parse_error: true,
      raw_output: output,
    };
  }

  const assistantText = extractAssistantText(payload);
  const sessionId = extractSessionId(payload);
  const summaryLine =
    assistantText
      .split("\n")
      .find((line) => line.trim().toUpperCase().startsWith("SUMMARY:")) || "";

  return {
    payload,
    assistantText,
    sessionId,
    summary: summaryLine.replace(/^SUMMARY:\s*/i, "").trim() || assistantText.slice(0, 240),
  };
}

async function telegramApi(method, body) {
  const res = await fetch(`https://api.telegram.org/bot${config.telegramToken}/${method}`, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify(body),
  });
  const data = await res.json();
  if (!data?.ok) {
    throw new Error(`Telegram API ${method} failed: ${JSON.stringify(data)}`);
  }
  return data;
}

async function sendTelegram(chatId, text) {
  if (!telegramEnabled) {
    return;
  }
  const message = truncateForTelegram(text);
  if (!message) {
    return;
  }
  await telegramApi("sendMessage", {
    chat_id: chatId,
    text: message,
  });
}

async function safeNotify(chatId, text) {
  if (!chatId) {
    return;
  }
  try {
    await sendTelegram(chatId, text);
  } catch (error) {
    await writeLog("telegram-notify-error", {
      error: String(error?.message || error),
    });
  }
}

async function teamSet(content) {
  const next = content.endsWith("\n") ? content : `${content}\n`;
  await writeFile(config.teamFile, next, "utf8");
}

async function teamAppend(line) {
  const next = line.endsWith("\n") ? line : `${line}\n`;
  await appendFile(config.teamFile, next, "utf8");
}

async function processTelegramMessage(msg, state) {
  const chatId = msg?.chat?.id;
  const fromId = String(msg?.from?.id || "");
  const isPrivate = msg?.chat?.type === "private";
  const rawText = (msg?.text || "").trim();

  if (!rawText || !isPrivate) {
    return;
  }
  if (fromId !== config.telegramAllowedUserId) {
    return;
  }
  state.lastTelegramChatId = String(chatId);

  const commandMatch = rawText.match(/^\/[a-z-]+/i);
  const command = commandMatch ? commandMatch[0].toLowerCase() : rawText.split(/\s+/)[0];
  const value = commandMatch ? rawText.slice(commandMatch[0].length).trim() : "";

  if (command === "/help") {
    await sendTelegram(
      chatId,
      [
        "Commands:",
        "/status",
        "/run",
        "/pause",
        "/resume",
        "/team-show",
        "/team-set <full TEAM.md content>",
        "/team-append <line>",
        "/directive <instruction for next run>",
        "Any plain text DM is treated as /directive.",
      ].join("\n"),
    );
    return;
  }

  if (command === "/status") {
    await sendTelegram(chatId, formatStatus(state));
    return;
  }

  if (command === "/pause") {
    state.paused = true;
    await saveState(state);
    await sendTelegram(chatId, "Paused.");
    return;
  }

  if (command === "/resume") {
    state.paused = false;
    state.forceRun = true;
    await saveState(state);
    await sendTelegram(chatId, "Resumed. Iteration queued.");
    return;
  }

  if (command === "/run") {
    if (state.paused) {
      await sendTelegram(chatId, "Team is paused. Use /resume first.");
      return;
    }
    state.forceRun = true;
    await saveState(state);
    await sendTelegram(chatId, "Manual iteration queued.");
    return;
  }

  if (command === "/team-show") {
    const text = await readFile(config.teamFile, "utf8");
    await sendTelegram(chatId, `TEAM.md\n\n${truncateForTelegram(text, 3500)}`);
    return;
  }

  if (command === "/team-set") {
    if (!value) {
      await sendTelegram(chatId, "Usage: /team-set <full TEAM.md content>");
      return;
    }
    await teamSet(value);
    state.forceRun = true;
    await saveState(state);
    await sendTelegram(chatId, "TEAM.md replaced. Iteration queued.");
    return;
  }

  if (command === "/team-append") {
    if (!value) {
      await sendTelegram(chatId, "Usage: /team-append <line>");
      return;
    }
    await teamAppend(value);
    state.forceRun = true;
    await saveState(state);
    await sendTelegram(chatId, "Appended to TEAM.md. Iteration queued.");
    return;
  }

  if (command === "/directive") {
    if (!value) {
      await sendTelegram(chatId, "Usage: /directive <instruction>");
      return;
    }
    state.pendingDirectives.push(value);
    state.forceRun = true;
    await saveState(state);
    await sendTelegram(chatId, "Directive queued.");
    return;
  }

  if (command.startsWith("/")) {
    await sendTelegram(chatId, `Unknown command: ${command}. Use /help.`);
    return;
  }

  state.pendingDirectives.push(rawText);
  state.forceRun = true;
  await saveState(state);
  await sendTelegram(chatId, "Instruction queued.");
}

async function pollTelegram(state) {
  if (!telegramEnabled) {
    return;
  }

  const updates = await telegramApi("getUpdates", {
    offset: state.telegramOffset,
    timeout: 20,
    allowed_updates: ["message"],
  });

  for (const item of updates.result || []) {
    state.telegramOffset = item.update_id + 1;
    await processTelegramMessage(item.message, state);
  }
}

async function runOneIteration(state) {
  state.busy = true;
  await saveState(state);

  try {
    const result = await runClaudeIteration(state);

    if (result.sessionId) {
      state.sessionId = result.sessionId;
    }
    state.lastRunAt = nowIso();
    state.lastSummary = result.summary;
    state.lastError = "";
    state.pendingDirectives = [];
    state.forceRun = false;
    state.nextRunAtEpochMs = Date.now() + intervalMs;

    await writeLog("iteration-success", result.payload);
    await safeNotify(
      state.lastTelegramChatId,
      [`Iteration complete at ${state.lastRunAt}`, `Summary: ${state.lastSummary}`].join("\n"),
    );
  } catch (error) {
    state.lastRunAt = nowIso();
    state.lastError = String(error?.message || error);
    state.forceRun = false;
    state.nextRunAtEpochMs = Date.now() + intervalMs;

    await writeLog("iteration-error", {
      error: state.lastError,
      stack: error?.stack || "",
    });
    await safeNotify(
      state.lastTelegramChatId,
      [`Iteration failed at ${state.lastRunAt}`, `Error: ${state.lastError}`].join("\n"),
    );
  } finally {
    state.busy = false;
    await saveState(state);
  }
}

function shouldRunIteration(state) {
  if (state.paused || state.busy) {
    return false;
  }
  if (state.forceRun) {
    return true;
  }
  if (!state.nextRunAtEpochMs) {
    return true;
  }
  return Date.now() >= state.nextRunAtEpochMs;
}

async function main() {
  await ensureFile(
    config.teamFile,
    [
      "# TEAM Bible",
      "",
      "Replace this with your mission. The team will execute against this file.",
      "",
    ].join("\n"),
  );

  let state = await loadState();
  await saveState(state);

  await writeLog("startup", {
    repoCwd: config.repoCwd,
    teamFile: config.teamFile,
    stateFile: config.stateFile,
    intervalSeconds: config.intervalSeconds,
    telegramEnabled,
  });

  while (!stopRequested) {
    try {
      await pollTelegram(state);
      if (shouldRunIteration(state)) {
        await runOneIteration(state);
      } else {
        await saveState(state);
        await sleep(1000);
      }
    } catch (error) {
      state.lastError = String(error?.message || error);
      await writeLog("loop-error", {
        error: state.lastError,
        stack: error?.stack || "",
      });
      await saveState(state);
      await sleep(3000);
    }
  }

  await writeLog("shutdown", { at: nowIso() });
}

await main();
