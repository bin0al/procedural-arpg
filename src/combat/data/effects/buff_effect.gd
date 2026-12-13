class_name BuffEffect
extends ActionEffect
## Applies timed bonuses to the user as the active phase ends.

## An exclusive buff can't be used again while it is active.
@export var exclusive: bool = true
@export_range(0.0, 600.0, 0.5, "suffix:s") var duration: float = 10.0
## Added to the user's damage bonus: 0.2 is +20%. Scaled by the user's buff strength.
@export var attack_bonus: float = 0.0
## A damage reduction layer of its own (Q37): 0.1 takes 10% off what is left after
## armour. Scaled by the user's buff strength.
@export_range(0.0, 1.0, 0.01) var damage_reduction: float = 0.0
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
	if attack_bonus != 0.0 or damage_reduction != 0.0 or mp_per_second != 0.0:
		var strength: float = user.stats.multiplier(Stat.BUFF_STRENGTH)
		var main: Buff = Buff.new(self, label, duration)
		main.attack_bonus = attack_bonus * strength
		main.damage_reduction = minf(damage_reduction * strength, 1.0)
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
