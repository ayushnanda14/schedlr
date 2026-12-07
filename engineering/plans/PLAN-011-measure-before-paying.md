# PLAN-011: Measure before paying (free-account path to Phase 5b)

- **Status:** Approved; spike in progress (it runs on your PC)
- **Created:** 2026-12-07
- **Approved:** 2026-12-07, by you: "can we implement whatever we can right now, and check if it is really needed and then add the integrations based on that?"
  - This covers only the work that needs no decision: the spike, the device checks and this plan.
  - The Teams integration itself (Phase 5b) still waits for D-01 and D-03, which these results will inform.
- **Related:** PLAN-001 Phase 5b, spikes S-1 to S-3, decisions D-01 (network exception) and D-03 (paid Apple Developer Program); PLAN-007 (briefing and alarm).

## Goal

Find out, with real numbers, whether the Teams integration needs the paid Apple account. Pay only if it does.

## What's possible on a free account (researched 2026-12-07)

| Need | Free account | Paid account |
|---|---|---|
| Local reminders, the briefing, AlarmKit wake alarm | Yes. Already built. | Yes |
| Keeping the app installed | Re-sign every 7 days (SideStore does it on the phone) | One year |
| A push from the PC to the phone while Anchor is closed | **No.** Push needs APNs, which is paid only. | Yes, from the PC directly, with no backend |
| Time-sensitive notifications | Unknown (S-3) | Yes |

Sources:
- [Apple forum on free-account push](https://developer.apple.com/forums/thread/768748)
- [7-day free profiles](https://developer.apple.com/forums/thread/667326)
- [free vs paid program](https://expo.dev/blog/apple-developer-program-explained-free-vs-paid)

## Steps

1. **S-1, done here:** `companion/windows/spike/teams-toast-probe.ps1`.
   - `-Check` tests whether Teams notifications are readable on the work PC.
   - `-Watch` logs a week of Teams notifications. It keeps the kind and whether you were away, with no text and no network.
   - `-Summary` prints the counts.
2. **S-1, you do this:**
   - Check company policy.
   - Optionally, check Graph consent: in Graph Explorer, run `GET /me/chats`.
3. **S-3, you do this:** check the AlarmKit alarm on the phone: in silent mode, during Focus, locked, and with the app closed.
4. **Decide, with the numbers:**
   - **Few important messages while away:** no paid account. Use Teams' own mobile notifications with a Focus filter. Anchor shows nothing from Teams, or a pull-based summary later.
   - **Many:** choose D-01 (allow the companion's network use) and D-03 (paid). Then plan Phase 5b: the companion sends APNs pushes to the phone.
5. **Only after step 4:** plan Phase 5b with its own plan and approval.

## Not built now, and why

- **iPhone pull from the PC over Wi-Fi.** It would need local-network permission and networking in the app, which is a D-01 exception. It can't deliver anything while the app is closed, which is the very thing a push solves. Revisit it if the numbers say a morning summary is enough.
- **An LLM (Grok or another) reading messages.** Work messages would go to a third party. That falls under D-07 and D-01, and isn't needed to count messages.

## Validation

- The script hasn't been run, because it was written on a Mac with no PowerShell. Claude Code on the PC runs it and fixes it under the rules in the spike README.
- Nothing in the iOS app changes.

## Progress log

- 2026-12-07: plan and spike script written; waiting for your `-Check` result.

## Outcome

_(Filled when step 4 is decided.)_
