# S24 — Multiplayer fixes and bandwidth

Source: code review of 2026-12-23, groups 1 and 2, approved by the user. Role: head engineer.

Done means: carried items don't jitter on clients; loose chickens and seagulls glide; Mage hits are checked against what
the attacker saw (capped); Locate can't be lost; refused joiners are never spawned; Steam lobbies show the build; voice
audio only goes to peers in range; chickens and player stance cost less. Loudness and distances stay as they are.

Not in this card (review groups 3 and 4): per-frame mouse look, lobby/HUD refresh cost, render profiling, splitting
`player.gd` / `match_manager.gd`, a reconnect window for the Mage.
