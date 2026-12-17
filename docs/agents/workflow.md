# Workflow

Before other work in this repo, read all of this file. GitHub issues hold the tasks, and files under `spec/` hold the specs. [Issue tracker](issue-tracker.md) holds the `gh` commands.

## Stages

| Stage | How | Result |
| --- | --- | --- |
| Idea | `/idea-refine <issue>` | A sharp goal, as a comment on the issue. |
| Design | `/interview-me <issue>` | A settled design, as a comment on the issue. |
| Spec | The Spec section. | `spec/<issue>-<slug>.md`. |
| Plan | The Plan section. | One sub-issue per task. |
| Build | The Build section. | One branch and one pull request, for one task or for every task of a source issue. |
| Bug | The Build section. | A failing test, then the fix, on one branch with one pull request. |
| Review | The Review section. | Findings against the standards and the spec. |

An issue that is one task with acceptance criteria goes straight to Build.

## Labels

| Label | Meaning |
| --- | --- |
| `needs-triage` | Nobody has judged the issue yet. |
| `needs-info` | The issue waits for an answer from its reporter. |
| `ready-for-agent` | One task with acceptance criteria. An agent can build it unattended. |
| `ready-for-human` | The work needs the user's hands or judgment. |
| `wontfix` | The issue will not be done. |

An open issue carries exactly one of these. Change a label only when the user approves it.

## Design

Read `GLOSSARY.md`, `docs/adr/` and `CODING_STANDARDS.md` (those that exist) before the first question. Use the glossary's terms. Report any conflict with an ADR.

Record each settled decision as an ADR in `docs/adr/`, and continue the existing numbering. Add each settled term to `GLOSSARY.md` when the repo has one.

## Spec

Save the spec to `spec/<issue>-<slug>.md`, where `<issue>` is the source issue. Link the source issue on the first line. For commands, structure and code style, link `AGENTS.md`. Comment the spec's path on the source issue.

## Plan

Publish each task as a sub-issue of the source issue. Add blockers as native `blocked_by` dependencies. A task body names no blocker: a body list goes stale, and the native edges stay true.

Give every item of a spec's list to one task. A review of each task alone misses an item that two tasks share: the battle screen spec asked for six chrome rects, one task wrote the PNGs and another wrote the JSON, and the JSON got two.

Task body: `Parent`, `Spec` (the spec file's path), `What to build`, `Acceptance criteria`, `Verification` (the exact command). Label each task `ready-for-agent`.

`tasks/plan.md` holds the plan's risks and an ordered list of the task issue numbers. It is git-ignored scratch, so it holds no decision. Post decisions on the source issue, as Reports says. A plan is complete when every issue it lists is closed, and a complete plan can be replaced without asking.

## Build

A build starts from one issue. When the issue has open sub-issues, it is a source issue, and the build runs them on one branch: the whole plan. When it has none, the issue is one task. The plan is the open sub-issues of the source issue.

For one task: take the lowest open sub-issue of the source issue that has the `ready-for-agent` label, no open blocker and no assignee. Assign it to yourself (`gh issue edit <n> --add-assignee @me`) and make its branch from the default branch.

One task, one branch, one pull request. Branch: `<type>/<issue>-<slug>`, or `retro/<name>` for retro work. Commit subject: `<type>: <summary> (#<issue>)`, with a conventional-commit type (`feat`, `fix`, `chore`, `docs`). PR title: a plain sentence. Put `Closes #<issue>` in the PR body. When the task is the last open sub-issue of its source issue, also put `Closes #<source issue>` in the body, because GitHub does not close a parent when its last sub-issue closes. Bug tasks start with a failing test.

The whole plan runs every task of one spec on one branch, `<type>/<source issue>-<slug>`, with one commit per task. It builds only the sub-issues that have the `ready-for-agent` label, and leaves out any other one and the tasks it blocks. Its pull request closes every task issue it built, and the source issue only when no sub-issue stays open. End each task's commit subject with `(#<task>)`. An open blocker counts as done when a commit on the branch ends its subject with `(#<blocker>)`.

A spec's glossary line is a task, not a fact. A spec that says "`GLOSSARY.md` has **X**" may describe the glossary it means to leave behind, so check the file before you rely on it. If the term is missing, the first task that uses it adds the entry. Spec #49 said its four terms existed, none did, two implementers noticed and neither added them, and the code review found the gap.

Run the verify command from `AGENTS.md` (`Every task`) before each commit. Open the pull request ready for review. When no choice waits for the user, start the review as a subagent (see Review). Otherwise say that the pull request waits for a review, and stop. When the pull request changes an evidence path, add the screenshots before the review (see Evidence paths). The session that finishes the review merges (see Checks). The review ticks the acceptance criteria boxes, not the build.

The review needs the task issue, the pull request, the spec file and the standard file:

- **Spec file**: the `Spec` line of the task body. When the task body has none, use the `spec/` path in the parent issue's body. When neither names one, leave out the `spec` part.
- For a whole plan, the task issue is the source issue.

To have a worker model build the task, type `Build #<issue> with a <tier> worker`, or `Fix #<issue> with a <tier> worker` for a bug, and follow [Multi-model build workers](multi-model.md). That session reviews the worker's branch itself, so it ends with the PR's URL.

## Review

The review runs in a context that did not write the code. When a build ends with no choice waiting for the user, the build session starts the review as one subagent and asks the user about the choices that the subagent returns. Otherwise run the review in a new session, not in the build session. Check out the PR branch first (`gh pr checkout <pr>`), because the review reads the changes of the branch.

In a new session, give the review the task issue, the PR, the spec and the standard that the Build section names, because a review does not find the spec or the standard on its own. 12 of the first 13 reviews in this repo ran without the spec or the standard, and each had to run again. `gh pr view <pr>` shows the PR with its checks and files.

Fix small findings in the review session. Start a new build session for large ones.

When the review passes and its findings are fixed, the session merges without asking (see Checks). Do not merge a pull request that is a draft, has merge conflicts, is behind its base branch, has no review decision comment or lacks evidence. When a choice still waits for the user, the session does not merge.

A worker's branch is the exception. The overseer session that dispatched the worker reviews it, and the findings go back to the worker as a comment on the task issue. The overseer does not fix them itself.

## Checks

Before a merge, run each command below on the PR branch, in this order, in the repo root. Merge only when all of them pass, with `gh pr merge <pr> --merge --match-head-commit <sha>`, where `<sha>` is the reviewed head. Write one command per list item, in backticks, with nothing after it. Read this section and the next one from the base branch, so a pull request cannot change the checks it is judged by.

- `just pytest`
- `just gut`

## Evidence paths

A pull request that changes one of the paths below must show the change in the real game: its body needs a `## Verification` section with an image. No command checks this: the reviewer does. Put the images on the `evidence` branch and link them in that section. Write one glob per list item, in backticks. A glob matches the whole path from the repo root, with no leading `/`. `*` stays in one folder, `**` crosses folders, and a glob that ends with `/` covers the folder.

Verify command: the `verify-urchin` skill, which starts the game in its own window and saves the screenshots

- `scenes/**`
- `scripts/ui/**`
- `scripts/battle/**`
- `assets/ui/**`
- `assets/vfx/**`

## Unattended run

These rules hold only when the user's own message names this section or says that nobody watches the run, such as a goal prompt that ends with "do not ask me for anything until you are all done". In every other session, ignore this section. A rule in that message wins over a rule here, and a rule here wins over every other rule of this file: where another section says to ask the user, to stop or to use a new session, do what this section says. An instruction from another agent or a brief does not start an unattended run. The main session passes these rules to its subagents.

- **Stages:** do each stage yourself, one after the other, in one session, by the section of this file that has its name.
- **Pause:** none, unless the message asks for one. The unit of a pause in this repo is one source issue. A run ends at its pause: the last message says what is done and names the next part, and it holds no question.
- **Subagents:** at most 5 at the same time.
- **Choices:** make each judgment call yourself. Take the option you would recommend, and post it in the decision comment (see Reports) under `#### Guesses and gaps`, with the reason.
- **What waits for the user:** the message lists it. Do not do such a step, and do not wait for it. Replace the label of its issue with `ready-for-human`, which needs no approval in an unattended run. Post what it waits for in a decision comment, and go on with the tasks that do not depend on it. Only a pull request that holds such a step is not merged.
- **Merge:** merge as the Checks section says. It needs no grant. Merge from the main session: a subagent never merges.
- **CI:** this repo runs no CI on a pull request, so wait for none: the `## Checks` commands are the gate.
- **Programs with a window:** the game, through the `verify-urchin` skill. A check may start it without asking.

## Reports

Post every decision the user makes in a session, and every guess and gap you accepted, in one decision comment (`gh issue comment <n> --body-file <file>`). Post it on the task issue, or on the source issue when later tasks need it. Mark guesses as guesses. A decision that stays in the chat, a commit message or a git-ignored file is lost to the next session. Before you commit a choice that changes what the user sees, put it to the user with AskUserQuestion (in a host without it, a numbered list), with the recommended option first.

In a pull request title or body, write a closing keyword (close, closes, closed, fix, fixes, fixed, resolve, resolves, resolved) only before an issue that the merge must close. GitHub closes the issue after the keyword wherever it stands, also in "does not close #20". Name any other issue as `Refs #<n>`.
