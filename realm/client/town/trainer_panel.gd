class_name TrainerPanel
extends PanelBase
## The trainer: her skills (skill 1 at level 10, skill 2 at 15, the ultimate at 40; each rank adds 15%, one rank
## every ten levels), her attribute points (one a level) and, at level 40, the choice of the class's two jobs: after
## THE CLASS TRIAL (its own station) and for coin (the gateway's price, `job_change_cost`, shown before the click).
## Each class skill has a second choice: the SWAP button trades the slot for it (free, back and forth, once its level
## is reached), and the hero takes the choice into her next field.

var last_result: String = ""


func opened() -> void:
	title = "THE TRAINER"
	shell.refresh_trial()


func paint_body(inner: Rect2) -> void:
	var h: Dictionary = shell.hero
	var x: float = inner.position.x
	var y: float = inner.position.y - 6
	var level: int = int(h.get("level", 1))
	var cls: int = int(h.get("class", 1))
	var job: int = int(h.get("job", GameNames.NO_JOB))
	UiKit.text(self, Vector2(x, y), "%s  LEVEL %d %s" % [String(h.get("name", "")), level, GameNames.class_name_of(cls)], 17, UiKit.BONE)
	UiKit.text(self, Vector2(x, y + 24), "%s XP EARNED" % GameNames.commas(int(h.get("xp", 0))), 12, UiKit.BONE_DIM)
	# Skills.
	UiKit.text(self, Vector2(x, y + 56), "SKILLS", 13, UiKit.GOLD)
	var skills: Array = GameNames.class_skills(cls, job, level, int(h.get("picks", 0)))
	var cooldown: int = shell.gear_bonus(GameNames.B_COOLDOWN)
	for i in skills.size():
		var s: Array = skills[i]
		var ry: float = y + 78 + i * 52.0
		var r := Rect2(x, ry, 352, 46)
		draw_rect(r, Color(0.07, 0.058, 0.066))
		draw_rect(r, Color(UiKit.GOLD_DIM, 0.4), false, 1.0)
		var rank: int = int(s[2])
		# The mouse on a skill says what it does at her level, in numbers (the core's sentence).
		if int(s[6]) >= 0:
			hit("skill:%d" % i, r)
			tip("skill:%d" % i, String(s[0]), GameNames.skill_words(int(s[6]), cls, level, cooldown), "RANK %d OF 5" % rank if rank > 0 else "HERS AT LEVEL %d" % int(s[1]))
		UiArt.draw_icon(self, UiArt.skill_icon(String(s[0])), Rect2(r.position + Vector2(7, 7), Vector2(32, 32)), Color.WHITE if rank > 0 else Color(0.55, 0.5, 0.5, 0.8))
		UiKit.text(self, r.position + Vector2(48, 4), String(s[0]), 15, UiKit.BONE if rank > 0 else Color(0.4, 0.38, 0.34))
		var other: String = String(s[5])
		UiKit.text(self, r.position + Vector2(48, 26), String(s[3]) + ("" if other == "" else "  ·  or " + other), 11, UiKit.BONE_DIM)
		if other != "":
			var slot: int = int(s[4])
			var second: bool = int(h.get("picks", 0)) & (1 << slot) == 0
			var pick: String = "pick:%d:%d" % [slot, 1 if second else 0]
			button(pick, Rect2(r.end.x + 6, ry + 8, 42, 30), "SWAP", rank > 0 and not busy, false, 10)
			tip(pick, other, GameNames.skill_words(int(s[7]), cls, level, cooldown), "THE OTHER CHOICE FOR THIS SLOT")
		if rank > 0:
			UiKit.text(self, Vector2(r.end.x - 10, r.position.y + 6), "RANK %d" % rank, 14, UiKit.GOLD, HORIZONTAL_ALIGNMENT_RIGHT)
			UiKit.text(self, Vector2(r.end.x - 10, r.position.y + 26), "+%d%% power" % ((rank - 1) * 15), 11, UiKit.BONE_DIM, HORIZONTAL_ALIGNMENT_RIGHT)
		else:
			UiKit.text(self, Vector2(r.end.x - 10, r.position.y + 14), "AT LEVEL %d" % int(s[1]), 13, Color(0.5, 0.35, 0.35), HORIZONTAL_ALIGNMENT_RIGHT)
	# The job.
	var jy: float = y + 78 + skills.size() * 52.0 + 8
	if cls != 0 and job == GameNames.NO_JOB:
		var t: Dictionary = shell.trial
		var passed: bool = bool(t.get("passed", false))
		var price: int = int(t.get("job_price", 0))
		var need: String = "JOB (at level %d, for good)" % GameNames.JOB_LEVEL
		if not t.is_empty():
			need = "JOB: LEVEL %d, %s, %s COIN" % [GameNames.JOB_LEVEL, "THE CLASS TRIAL PASSED" if passed else "AFTER THE CLASS TRIAL", GameNames.commas(price)]
		UiKit.text(self, Vector2(x, jy), need, 13, UiKit.GOLD)
		var jobs: Array[int] = GameNames.class_jobs(cls)
		for i in jobs.size():
			var jr := Rect2(x + i * 202.0, jy + 22, 196, 62)
			# The trainer says in words why not (the trial, the coin): the button only waits for the level.
			var can: bool = level >= GameNames.JOB_LEVEL and not busy
			button("job:%d" % jobs[i], jr, GameNames.JOBS[jobs[i]], can, false, 14)
			var ultimate: int = GameNames.job_ultimate(jobs[i])
			tip("job:%d" % jobs[i], "%s (%s)" % [GameNames.JOBS[jobs[i]], GameNames.JOB_ROLES[jobs[i]]], GameNames.job_note(jobs[i]), "%s: %s" % [GameNames.skill_name(ultimate), GameNames.skill_words(ultimate, cls, level, cooldown)])
			UiKit.paragraph(self, jr.position + Vector2(4, 64), GameNames.job_note(jobs[i]), 190.0, 10, UiKit.BONE_DIM)
	# Points.
	var px: float = x + 450
	UiKit.text(self, Vector2(px, y + 56), "ATTRIBUTE POINTS", 13, UiKit.GOLD)
	var unspent: int = int(h.get("unspent", 0))
	UiKit.text(self, Vector2(inner.end.x, y + 56), "%d TO SPEND" % unspent, 13, UiKit.GOOD if unspent > 0 else UiKit.BONE_DIM, HORIZONTAL_ALIGNMENT_RIGHT)
	var stats: Array = h.get("stats", [0, 0, 0, 0, 0, 0])
	var race: int = int(h.get("race", 0))
	for i in 6:
		var ry: float = y + 78 + i * 52.0
		var spent: int = int(stats[i])
		var bonus: int = int((GameNames.RACE_BONUS[race] as Array)[i])
		var gear: int = shell.gear_points(i)
		var now: String = String(RealmLink.attribute_now(i, spent + bonus + gear))
		# The mouse on an attribute says what a point does (the core's sentence) and what hers comes to.
		hit("stat:%d" % i, Rect2(px - 4, ry, 288, 40))
		tip("stat:%d" % i, GameNames.STATS[i], GameNames.stat_note(i), "NOW: " + now)
		UiArt.draw_icon(self, UiArt.named_icon("stat_" + GameNames.STATS[i].to_lower()), Rect2(px - 2, ry + 4, 32, 32))
		UiKit.text(self, Vector2(px + 36, ry + 2), GameNames.STATS[i], 15, UiKit.BONE)
		# Where the total comes from, right-aligned before it, so a long total never runs into it.
		UiKit.text(self, Vector2(px + 248, ry + 6), "SPENT %d  RACE %d  GEAR %d" % [spent, bonus, gear], 10, UiKit.BONE_DIM, HORIZONTAL_ALIGNMENT_RIGHT)
		UiKit.text(self, Vector2(px + 36, ry + 24), now, 11, UiKit.GOOD if spent + bonus + gear > 0 else UiKit.BONE_DIM)
		UiKit.text(self, Vector2(px + 280, ry + 4), "%d" % (spent + bonus + gear), 18, UiKit.GOLD, HORIZONTAL_ALIGNMENT_RIGHT)
		button("pt:%d:1" % i, Rect2(px + 290, ry + 4, 46, 30), "+1", unspent >= 1 and not busy, false, 13)
		button("pt:%d:5" % i, Rect2(px + 342, ry + 4, 46, 30), "+5", unspent >= 5 and not busy, false, 13)
	UiKit.text(self, Vector2(x, inner.end.y - 14), last_result, 12, UiKit.GOLD)


func press_body(id: String) -> void:
	if id.begins_with("pt:"):
		var p: PackedStringArray = id.split(":")
		var r: Dictionary = await do(GwWire.spend_point(shell.hero_id(), int(p[1]), int(p[2])))
		done_sound(r, "bell")
		if int(r["t"]) == GwWire.R_OK:
			last_result = "+%s %s" % [p[2], GameNames.STATS[int(p[1])]]
	elif id.begins_with("pick:"):
		var q: PackedStringArray = id.split(":")
		var r3: Dictionary = await do(GwWire.choose_skill(shell.hero_id(), int(q[1]), q[2] == "1"))
		done_sound(r3, "bell")
		if int(r3["t"]) == GwWire.R_OK:
			var now: Array = GameNames.class_skills(int(shell.hero.get("class", 1)), GameNames.NO_JOB, 60, int(shell.hero.get("picks", 0)))
			last_result = "SKILL %d IS NOW %s" % [int(q[1]) + 1, String((now[int(q[1])] as Array)[0])]
	elif id.begins_with("job:"):
		var j: int = int(id.trim_prefix("job:"))
		var r2: Dictionary = await do(GwWire.choose_job(shell.hero_id(), j), "SHE IS NOW A %s" % GameNames.JOBS[j])
		done_sound(r2, "bell")
		if int(r2["t"]) == GwWire.R_SMITH:
			last_result = "A %s, FOR GOOD: %s COIN TO THE TRAINER" % [GameNames.JOBS[j], GameNames.commas(int(r2["amount"]))]
