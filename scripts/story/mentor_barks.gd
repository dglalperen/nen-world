class_name MentorBarks
extends RefCounted
## Oboro's few words in the graduation bout (OpponentBarks lines, the keys
## SparringPartner voices, plus the Hatsu's own: well, lantern). Dry, calm,
## a teacher's even in a real fight. The set pieces' longer lines are the
## chapter's (StoryChapterGraduation). SPLIT_REMARK is his aside on the
## Ryu split, shown once by the HUD.

## The first time the player moves the Ryu split (RyuSplitHud): what a
## lean costs, in Oboro's words.
const SPLIT_REMARK := "Seventy in the fists leaves thirty for your ribs. Lean knowing that."

const LINES := {
	&"bow_in": ["Don't hold anything back. I won't.", "Show me all of it."],
	&"line_caught": ["Followed the light, didn't you.", "Where were you looking?"],
	&"line_guarded": ["Good. Forearms up."],
	&"line_dodged": ["Hm. You didn't look at it.", "Good. Ignore the bright thing."],
	&"cocoon": ["You hit me. I let you.", "Careful what you touch."],
	&"break_bind": ["Not like that.", "Thirty years of Ren, child."],
	&"compelled": ["Hm. Clever."],
	&"counter_ko": ["I can see that Ko from here.", "You gather like a sunrise. Slowly, and everyone sees."],
	&"counter_in": ["Hiding it from me? I taught you that.", "In. Good. I'll look anyway."],
	&"counter_field": ["I'll stay out of that, thank you."],
	&"counter_ranged": ["Same angle twice is a habit.", "I've seen that one."],
	&"counter_guard": ["Guard after you swing. Always.", "There's the gap I told you about."],
	&"hit_hard": ["Ah. That one was real.", "Good. Again."],
	&"yield": ["Enough. Enough.", "That's it. That's the one."],
	&"won": ["Breathe.", "Sit down before you fall down."],
	&"tier_up": ["..."],
	&"well": ["You weren't looking at the ground.", "Gyo, apprentice. Gyo."],
	&"lantern": ["You watched the lantern.", "Pretty, isn't it."],
}
