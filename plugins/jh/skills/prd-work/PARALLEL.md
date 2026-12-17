# Parallel: lanes

`/jh:prd-work <N> parallel[:<max>]` splits the PRD's children into **lanes**. A lane is an ordered list of children in one area of the code, worked by one background subagent in its own worktree, all pushing to the one PRD branch. You are the **orchestrator**: you plan the lanes, start and move them, and finish the PRD. You don't write lane code yourself, except fixes at the end.

## 1. Plan the lanes

Read every open child: its `## Blocked by`, its `## What to build`, and the modules and pages it names. Then:

1. **Find the foundation.** That's a child most others are blocked by (usually the tracer, the PRD's first slice). It runs first, alone in lane 1, and the lanes that depend on it start when it's pushed.
2. **Group by area.** Children that edit the same modules, pages or context functions go in the same lane, in dependency order. That way two lanes rarely edit one file, and their rebases rarely conflict.
3. **Respect blockers across lanes.** A child may sit in a lane whose earlier children don't block it. The lane checks each child's blockers before starting it, and stops and reports when they aren't met.
4. **Count the lanes:** one per independent area, at most `<max>` (default **4**). With fewer than two lanes of two or more children, tell the user parallel buys nothing here and run serial.

Show the plan as a table (lane, area, children in order, what each lane waits for) and the order lanes start in. In **afk**, start without waiting. In **hitl**, wait for approval.

## 2. Create the lane worktrees and the brief

- [ ] For each lane that can start now: `scripts/worktree.sh create prd-<N>-lane-<k> lane/prd-<N>-<k> origin/<prd-branch> _prd<N>_lane<k>`. Create a waiting lane's worktree when it starts, so it begins from the newest branch.
- [ ] Write the **lane brief** into the session's scratchpad from [LANE-BRIEF.md](LANE-BRIEF.md), filling every `{{…}}`. Write the **shared code layout** section from step 1's areas: which lane owns which modules, and to put new logic in new modules rather than all editing one large file.

## 3. Start the lanes

Start each lane as a **background** subagent (Agent tool, `general-purpose`, `run_in_background: true`). Its prompt names:

- the brief's path ("read it first and follow it exactly");
- its worktree and partition;
- its children, in order;
- its area, and what the other lanes are doing at the same time;
- when to stop and report. A foundation lane stops after the foundation child, so dependent lanes can start.

Ask each lane for a report per child: the commit SHA, what changed, and anything notable. A foundation lane also reports its module and function layout, one line each.

## 4. Orchestrate

Each lane reports when it stops; you're notified, so don't poll. On each report:

- [ ] **Verify** on GitHub that each child it names is `code-complete` with its criteria ticked.
- [ ] **Read it for deviations and defects.** A deviation from the PRD that is better, or harmless: tell the user in a line. A defect in a lane's own work: send it back to that lane with `SendMessage` (it keeps its context). A defect in another lane's area: `/jh:prd-create-issue`, then add it to the right lane.
- [ ] **After the foundation lands:**
  - append its reported layout to the brief, under "Laid by #<child>: build on it, don't restructure it";
  - start the dependent lanes (step 2's worktree, then step 3);
  - continue the foundation lane with `SendMessage`.
- [ ] **A lane that stopped on a blocker:** once the blocker is code-complete, resume it with `SendMessage`.
- [ ] **Keep the user informed:** one short line per report (which lane, what landed, what's next). Tables only when the picture changes.

Every child code-complete and every lane stopped → SKILL.md step 4.

## 5. The full suite, split

Using every lane worktree cuts the one full run's wall-clock time:

1. Align every lane worktree with the branch: `git -C <wt> merge --ff-only origin/<prd-branch>`. A worktree with changes, or one that can't fast-forward, has unpushed work: find out why before going on.
2. Migrate each lane's partition.
3. Put the largest apps (the domain app, the web app) each on its own lane, and spread the rest. Run `scripts/suite.sh <wt> _prd<N>_lane<k> <log-dir> <apps…>` for each lane at once, in one background command, and wait for its notification.
4. A failure the PRD caused: fix it in one lane worktree, commit, push, and re-run that app. A failure that also fails on `main`: note it for the PR.

The rebase onto `main` and the PR then run from one lane worktree, per SKILL.md step 4. Cleanup then removes every lane worktree, its `lane/` branch and its partition.

## Lessons (worth putting in the brief)

These come from two real runs (14 children in 4 lanes, and 8 children in 3 lanes):

- **Run the full suite even when every lane's targeted runs pass.** Both PRDs' full runs caught defects no lane saw:
  - a test that sorted fixtures by a field registration drops;
  - the company's name spelled out where a name test requires the single source of truth.
- **Rebased commits get new SHAs.** A lane worktree left at the pre-rebase head is merged by content, not ancestry. Check it with `git cherry` before deleting its branch.
- **Lanes that each own an area rebased cleanly almost every time.** Conflicts came only where two lanes touched one LiveView's assigns or one context module's delegates, and the lane resolving it kept both sides.
- **Messages to a lane that is still running wait for its next tool round.** A lane may finish a child before reading a change of order. Plan for the message landing late.
