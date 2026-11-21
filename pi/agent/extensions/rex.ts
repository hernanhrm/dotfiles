/**
 * Rex session context for Pi.
 *
 * `rex skill setup` installs the skill, then skips the SessionStart hook
 * because Pi has no command hooks. This extension runs the same command the
 * Claude and Codex hooks run and adds its output to the system prompt.
 *
 * Remove this file if a future Rex release installs a Pi hook itself.
 */

import { execFile } from "node:child_process";
import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";

const SECTION = "rex";
const LONG_RUN_SECTION = "rex_long_running";
const TIMEOUT_MS = 5000;

const LONG_RUN_POLICY = `When this session is inside Rex and you are about to run a command that keeps running or is likely to take more than a few seconds, do not run it with the bash tool. Open it in a floating Rex pane instead, then keep working here.

Long-running means a dev server, watcher, tail -f, monitor, long build, test suite, or anything the user would want to watch. Quick commands stay in the bash tool: ls, git status, rex itself, and short checks. If the user asks to run the command in this pane, do that instead.

Create the pane with focus left here. Replace LABEL, CWD, and the command. Use sh -c when the command needs a shell. The pane stays open after the command exits so its output can be read.

rex api call -s "$REX_SESSION" session.new_layer '{"bounds":[0.52,0.46,0.44,0.46],"focus":false,"layout":{"block":{"flavor":"com.superlogical.terminal.shell","label":"LABEL","options":{"shell":"none","cwd":"CWD","command":["sh","-c","COMMAND"],"exit":{"on_completion":false}}}}}'

Save .block_ids[0]. Capture that block to confirm the command started. Do not send input to your own pane.`

function sessionStartContext(): Promise<string | undefined> {
	return new Promise((resolve) => {
		execFile(
			"rex",
			["__internal", "session-start", "--agent", "pi"],
			{ timeout: TIMEOUT_MS, encoding: "utf8" },
			(error, stdout) => {
				if (error) {
					resolve(undefined);
					return;
				}
				resolve(stdout.trim());
			},
		);
	});
}

export default function rexExtension(pi: ExtensionAPI) {
	let context: Promise<string | undefined> | undefined;

	pi.on("session_start", () => {
		context = undefined;
	});

	pi.on("before_agent_start", async (event) => {
		context ??= sessionStartContext();
		const text = await context;
		if (text === undefined) {
			context = undefined;
			return;
		}
		if (text) {
			event.systemPromptOptions.sections[SECTION] = text;
			event.systemPromptOptions.sections[LONG_RUN_SECTION] = LONG_RUN_POLICY;
		} else {
			delete event.systemPromptOptions.sections[SECTION];
			delete event.systemPromptOptions.sections[LONG_RUN_SECTION];
		}
	});
}
