# Small chosen departures

[#1](https://github.com/julian-perge/urchin/issues/1) asks for an ADR for any departure from the original that a player could notice. The port audit of 2026-12-15 ([report](../research/2026-12-15-port-audit.md), decisions D5 and D6) found seven small ones with no ADR. The project owner accepted them on [#506](https://github.com/julian-perge/urchin/issues/506). The two that the audit proposed to close instead, the "New Achievement!" banner and the two item sounds, are in the port since [#511](https://github.com/julian-perge/urchin/issues/511).

AS paths below are relative to `dev/source_files/action_script/`.

## The departures

- **A Window shows its refusals in a label.** The original shows why an item or a talent is refused, `ITEMERROR` and `TALENTERROR`, in the Combat text banner (`DefineButton2_2981/BUTTONCONDACTION on(press).as:110-126` and `DefineButton2_3096/BUTTONCONDACTION on(release).as:6-26`). The Inventory, the Store and the Abilities Window of the port each hold a status label for it, next to what the player pressed.
- **A hotbar button closes its own Window.** The original's buttons only open one (`DefineButton2_3184/BUTTONCONDACTION on(release).as:6`). In the port a second press on the same button closes it again.
- **No "You cannot move yet" once the fight is decided.** The original's click listener goes on showing it after `winCondition` is set (`frame_217/DoAction.as:21`). The port shows nothing while the half-turn that decided the battle still plays, because no move comes after it.
- **An empty face well for 11 speakers.** Metabii, Frost Terror, Frost Lord, Cult Leader, Tunnel Beast, Shunny, Bunny, Flower Zombie, Nostalgia, Doctor Klima and Versu the Corruptor have no frame in the face clip, DefineSprite 2978. `gotoAndStop` does nothing for a missing label, so the original shows the face of the last speaker beside their lines. The port shows no face ([#156](https://github.com/julian-perge/urchin/issues/156)).
- **"(corrupted)" on a save slot.** The original has no text for a slot it cannot read. The port shows it for a slot file that does not load as a save.
- **Proceed works at once at the level cap.** The original counts the same frames for every player before Proceed answers (`DefineSprite_3142/frame_9/PlaceObject3_3002_1197/CLIPACTIONRECORD onClipEvent(enterFrame).as:5-12`), also for a player at level 30 whose bar does not move. The port waits only while the bar moves.
- **English only.** The original opens on a language choice and holds a full German table, `KrinLang.GERMAN` (`frame_1/DoAction.as:2254`). The port has no such choice and reads the English table, so `strings.json` holds one language.

## Consequences

- None of these needs a fix, and a test may pin any of them.
- A later change to one of them supersedes its line here.
