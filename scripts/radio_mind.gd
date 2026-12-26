class_name RadioMind
extends RefCounted
## What the crews of other ships say over the radio, and what they make of what you write.
## For now they pick from ready-made lines and look for words they know. Anything with the same
## two functions, reply() and line(), can take its place: set Radio.mind.

## For each kind of encounter: "hail" when your antenna comes within range and they don't know where
## you are, "warn" when they see you, "again" the next time, "good" when you go, "angry" when they
## open fire, "hit" when you shot at them, and the answers to each of TOPICS.
const LINES := {
	"escort": {
		"hail": ["Our receiver just picked up your antenna. This frigate is under escort. Keep your distance.", "Unknown ship, we hear you but we don't see you. Let's keep it that way."],
		"warn": ["Unknown ship, you are too close to this frigate. Turn away now, or we open fire.", "This is the escort. We see you. Leave, or be shot at."],
		"who": ["Frigate escort. That is all you need to know."],
	},
	"patrol": {
		"hail": ["Patrol here. We have a new radio on our list. Stay clear of us.", "This is a patrol. We know someone is around. Don't come looking for us."],
		"warn": ["You there, this is a patrol. Clear the area, or we will shoot.", "We see you. Turn around and leave, or we open fire."],
		"who": ["A patrol. We keep strangers out of here."],
	},
	"convoy": {
		"hail": ["Mining convoy to unknown ship: this rock is taken. Find another one.", "We hear your radio. We are loading ore and don't want visitors."],
		"warn": ["This is a mining convoy. You are too close to our ore. Go away, or our guns will see to it.", "Unknown ship, back off from the convoy. We will shoot."],
		"who": ["Mining convoy. The ore is ours and so is the rock."],
	},
	"diggers": {
		"hail": ["Hello? Someone's radio just came on. We are only digging here.", "Miners here. We have this rock, there are plenty of others."],
		"warn": ["Hey, this is our rock. Leave, or our guard starts shooting.", "Miners to unknown ship: too close. Go away, or you will be shot at."],
		"who": ["Just miners with a rock and a guard."],
	},
	"battle": {
		"hail": ["Unknown radio, there is a fight going on here. Stay out of it.", "Whoever you are, this is not your battle."],
		"warn": ["You there! Stay out of this fight, or you are next.", "Unknown ship, get out of here or be shot at."],
		"good": ["Wise. Stay away.", "Good. This is not your fight."],
		"who": ["Busy. Stay out of our way."],
	},
	"wreck": {
		"hail": ["We hear you. The wreck we are guarding is not up for grabs.", "Salvage crew here. This wreck is claimed."],
		"warn": ["This wreck is ours. Go away, or be shot at.", "Hands off the wreck. Leave now, or we open fire."],
		"who": ["Salvage crew. We found the wreck first."],
		"trade": ["The cargo stays here."],
	},
	"hunters": {
		"hail": ["We hear your radio. We will find the rest of you.", "There you are. Don't bother running.", "Nice antenna. We'll take it, and the ship under it."],
		"angry": ["Got you."],
		"hit": ["That was a mistake.", "It shoots back. Good."],
		"good": ["You can hide, but your radio is still on."],
		"who": ["The last people you will talk to."],
		"hello": ["Hello, prey."],
		"leaving": ["No, you're not."],
		"sorry": ["Nothing personal."],
		"threat": ["Big words. Come and show us."],
		"trade": ["We take what we want."],
		"other": ["Keep talking."],
	},
}
## Miners without a guard have nothing to shoot with.
const UNARMED := {
	"warn": ["Please leave us alone, this is our rock.", "We see you. We don't want any trouble, please go away."],
	"again": ["You again? Please, just go."],
	"angry": ["They're not leaving. Pack up, we're getting out of here!"],
	"hit": ["Mayday! We're being shot at!", "Stop shooting! We're miners!"],
	"who": ["Just miners. We have nothing worth fighting over."],
	"threat": ["All right, all right! We're leaving."],
	"busy": ["Leave us alone!"],
}
const ANYONE := {
	"again": ["You again? Leave right now. We won't wait as long this time.", "We told you once. Go, or we shoot."],
	"good": ["Good. Keep going.", "We don't see you any more. Keep it that way."],
	"angry": ["You were warned. Open fire!", "Time's up. Firing."],
	"hit": ["We're hit! Return fire!", "They're shooting at us! All guns on them!"],
	"loss": ["We lost one!", "One of ours is gone!"],
	"busy": ["The time for talking is over.", "Too late for that."],
	"hello": ["Hello. Now keep your distance.", "We hear you. What do you want?"],
	"leaving": ["Then go. We're watching.", "Good. Don't take too long."],
	"sorry": ["Fine. A few more seconds, then we shoot.", "Then prove it and turn around."],
	"safe": ["You're in the safe zone. Lucky you.", "Safe zone. Break off, everyone."],
	"hurry": ["You said that already. Go!", "Less talking, more flying."],
	"calm": ["No harm done. Just stay away from us.", "All right. Stay where you are and we get along."],
	"threat": ["Try it and see what happens.", "Big words for someone we can't even see."],
	"dared": ["Was that a threat? Open fire!"],
	"help": ["We can't help you. Try the station.", "Not our problem."],
	"trade": ["We're not trading. The station does.", "Nothing for sale here."],
	"thanks": ["Sure."],
	"other": ["Say again?", "We don't have time for this.", "Whatever you say. Keep your distance."],
}
## What a message can be about, and the words that show it. The first that fits counts.
const TOPICS := {
	"sorry": ["dont shoot", "do not shoot", "dont fire", "hold fire", "cease fire", "i surrender", "we surrender", "sorry", "no harm", "peace", "friend", "friendly", "mean no", "not a threat", "mistake"],
	"leaving": ["leaving", "ill leave", "i will leave", "ill go", "i will go", "im going", "i am going", "going away", "on my way", "backing off", "moving away", "turning around", "bye", "goodbye"],
	"threat": ["shoot", "kill", "destroy", "die", "attack", "fire", "blow", "leave", "go away", "get out", "back off", "get lost", "your ship is mine", "give me", "surrender", "or else"],
	"who": ["who", "what are you", "identify", "your name", "what is this", "where are you"],
	"help": ["help", "mayday", "sos", "stranded", "out of fuel", "stuck", "rescue"],
	"trade": ["trade", "buy", "sell", "ore", "cargo", "money", "deal"],
	"thanks": ["thanks", "thank you", "thx"],
	"hello": ["hello", "hi", "hey", "greetings", "good morning", "good evening", "anyone", "hola"],
}

var _said := {} # the line of each list that came last


## What somebody wants who writes this.
func topic(text: String) -> String:
	var plain := " "
	for c in text.to_lower().replace("'", "").replace("’", ""):
		plain += c if c >= "a" and c <= "z" or c >= "0" and c <= "9" else " "
	plain += " "
	while plain.contains("  "):
		plain = plain.replace("  ", " ")
	for name: String in TOPICS:
		for word: String in TOPICS[name]:
			if plain.contains(" %s " % word):
				return name
	return "other"


## What a group answers to a message, and what it does about it: "do" is one of
## Encounters.DECISIONS, "about" what to say, and "else" what to say if that can't be done.
func reply(g: Dictionary, text: String) -> Dictionary:
	var what := topic(text)
	if g.kind == "hunters":
		return {"do": "nothing", "about": what}
	if g.alert:
		return {"do": "nothing", "about": "busy"}
	match what:
		"threat":
			return {"do": "attack", "about": "dared", "else": "threat"} if Encounters.armed(g) else {"do": "leave", "about": "threat", "else": "busy"}
		"sorry", "leaving" when g.warned:
			return {"do": "wait", "about": what, "else": "hurry"}
		"sorry":
			return {"do": "nothing", "about": "calm"}
	return {"do": "nothing", "about": what}


## What a group says about something, or "" if they would rather say nothing.
func line(kind: String, armed: bool, about: String) -> String:
	var lines: Array = []
	for from: Dictionary in [LINES.get(kind, {}) if armed else UNARMED, LINES.get(kind, {}), ANYONE]:
		if from.has(about):
			lines = from[about]
			break
	if lines.is_empty():
		return ""
	var choice: Array = lines.filter(func(l: String) -> bool: return lines.size() == 1 or l != _said.get(lines[0]))
	var said: String = choice.pick_random()
	_said[lines[0]] = said
	return said
