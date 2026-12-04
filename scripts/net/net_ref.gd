class_name NetRef
extends RefCounted
## How the network names a body: [kind, id]. Players by peer id; the host's
## training dummies and loose props by their index in NetWorld's sorted lists
## (the same scene on every machine, so the same index).

const NONE := 0
const PLAYER := 1
const DUMMY := 2
const PROP := 3
## The host's sparring partners: Tsumugi by index (NetPartners), wanderers
## by WANDERER_BASE + their net id.
const PARTNER := 4
const WANDERER_BASE := 100
