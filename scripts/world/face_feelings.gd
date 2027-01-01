class_name FaceFeelings
extends RefCounted
## S26-1: how a face shows what somebody feels as they speak (the emotion that comes with every line of dialogue: DialogueValidator.EMOTIONS) or
## do something (Emotes). Pure: PersonFigure moves the brows, eyes, mouth and head. Only looks.

## up: the brows lifted (metres); worry: their inner ends up (radians); eyes: how wide open; smile: how big (below 0: turned down); tilt: the head
## leans (radians); nod: it nods along.
const CALM := {"up": 0.0, "worry": 0.0, "eyes": 1.0, "smile": 1.0, "tilt": 0.0, "nod": 0.0}
const ALL := {
	"neutral": CALM,
	"warm": {"up": 0.003, "worry": 0.04, "eyes": 0.9, "smile": 1.25, "tilt": 0.03, "nod": 0.3},
	"curious": {"up": 0.012, "worry": -0.06, "eyes": 1.08, "smile": 0.9, "tilt": 0.11, "nod": 0.0},
	"thoughtful": {"up": -0.003, "worry": -0.1, "eyes": 0.78, "smile": 0.7, "tilt": -0.07, "nod": 0.0},
	"cheerful": {"up": 0.011, "worry": 0.03, "eyes": 0.8, "smile": 1.6, "tilt": 0.04, "nod": 0.6},
	"concerned": {"up": 0.005, "worry": 0.34, "eyes": 1.0, "smile": -0.7, "tilt": 0.05, "nod": 0.0},
	"wistful": {"up": 0.003, "worry": 0.24, "eyes": 0.76, "smile": 0.6, "tilt": -0.06, "nod": 0.0},
	"encouraging": {"up": 0.009, "worry": 0.05, "eyes": 0.92, "smile": 1.45, "tilt": 0.0, "nod": 1.0},
}
const PARTS: Array[String] = ["up", "worry", "eyes", "smile", "tilt", "nod"]
## How long the face keeps it after the last word (seconds).
const LINGERS := 5.0


static func of(feeling: String) -> Dictionary:
	return ALL.get(feeling, CALM)


## How long it takes to say `line` (seconds).
static func seconds(line: String) -> float:
	return clampf(line.length() * 0.055, 1.0, 7.0)


## How far the mouth is open `t` seconds into talking: 0..1, by syllables, with little stops between words.
static func talk(t: float) -> float:
	var word := 0.5 + 0.5 * sin(t * 2.9 + sin(t * 1.3) * 1.7)
	return absf(sin(t * 9.5 + sin(t * 3.7))) * smoothstep(0.12, 0.4, word)
