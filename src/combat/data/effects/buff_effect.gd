class_name BuffEffect
extends ActionEffect
## Applies timed bonuses to the user as the active phase ends.

## An exclusive buff can't be used again while it is active.
@export var exclusive: bool = true
@export_range(0.0, 600.0, 0.5, "suffix:s") var duration: float = 10.0
## Added to the attack multiplier: 0.2 is +20%.
@export var attack_bonus: float = 0.0
## Added to defense as points: 0.1 turns 30% into 40%. A placeholder reading until D4.
@export var defense_bonus: float = 0.0
@export var mp_per_second: float = 0.0
@export_group("Threat")
@export var threat_multiplier: float = 1.0
@export_range(0.0, 600.0, 0.5, "suffix:s") var threat_duration: float = 0.0
@export_group("Poison")
## The next N attacks that land add poison; the buff lasts until they are spent.
@export var poison_charges: int = 0
@export var poison_dps: float = 0.0
@export_range(0.0, 60.0, 0.5, "suffix:s") var poison_duration: float = 0.0


func can_start(user: Fighter) -> bool:
	return not exclusive or not user.has_buff_from(self)


func release(user: Fighter, spec: ActionSpec) -> int:
	var label: String = spec.display_name if spec != null else ""
	if attack_bonus != 0.0 or defense_bonus != 0.0 or mp_per_second != 0.0:
		var main: Buff = Buff.new(self, label, duration)
		main.attack_bonus = attack_bonus
		main.defense_bonus = defense_bonus
		main.mp_per_second = mp_per_second
		user.add_buff(main)
	if threat_multiplier != 1.0 and threat_duration > 0.0:
		var threat: Buff = Buff.new(self, label + " (threat)", threat_duration)
		threat.threat_multiplier = threat_multiplier
		user.add_buff(threat)
	if poison_charges > 0:
		var poison: Buff = Buff.new(self, label, Buff.UNTIL_SPENT)
		poison.poison_charges = poison_charges
		poison.poison_dps = poison_dps
		poison.poison_duration = poison_duration
		user.add_buff(poison)
	return 0
