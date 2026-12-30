class_name Tuning
extends RefCounted
## Every balance constant in one place. Views never read this file.

# run
const HERD := 14
const DT := 0.1
const MAX_TICKS := 1500
const E0 := 100.0
## clay each part takes at normal size: eyes, legs, shell, fins, spikes, antennae. Small is one less, large one more.
const CLAY: Array[int] = [2, 3, 3, 2, 3, 2]
## how much of a gene a small, normal and large part carries: benefit and cost alike
var part_small := 0.9
var part_large := 1.1

# body form, per step (-2..2)
var f_long := 0.08       # length
var f_tall := 0.08       # height
var f_wide := 0.08       # width
var f_long_speed := 0.035
var f_wide_speed := -0.04
var f_wide_lift := 0.05
var f_wide_hold := 0.03
var f_wide_climb := -0.05
var f_tall_sight := 0.15
var f_store := 0.6      # energy carried goes with volume to this power

# speed, metres per second
var v_base := 1.25
var v_legs := 0.50
var v_fins := -0.22
var v_mass_pow := -0.16

# mass
var m_shell := 0.95
var m_legs := 0.18
var m_fins := 0.10
var m_spikes := 0.28
var m_ant := 0.04
var lift_body := 1.12
var lift_fins := 0.75

# wind
var wind_k := 1.15
var sail_body := 0.52
var sail_legs := 1.00
var sail_fins := 0.65
var sail_ant := 0.06
var hold_mass := 0.55
var hold_spikes := 1.05
var duck_sail := 0.38
var tumble_v := 12.0
var tumble_dmg := 0.42
var gust_len := 3.0
var get_up := 0.9
var gust_gap := 5.2

# bog
var bog_v := 0.42
var bog_v_fins := 1.30
var bog_v_spikes := 0.50
var sink_rho := 0.78
var sink_k := 0.62

# slope
var climb_base := 0.60
var climb_legs := 0.70
var climb_spikes := 0.25

# stalker
var heat_eyes := 0.75
var heat_lock := 1.10
var heat_plain := 0.17
var gaze_half := 0.17
var sweep_period := 11.0
var turn_sweep := 0.75
var turn_lock := 1.1
var hum_pull := 0.95

# the beats of the island, and holding still (see Live)
var great_wind := 1.9
var glare_heat := 1.0
var swell_sink := 0.65
var held_sail := 0.25    # what is left of the sail when the herd is held down
var held_tall := 0.6     # and of its height
var held_heat := 0.25    # and of what the stalker's look does
var held_upkeep := 0.2    # and of its hunger
var live_energy := 1.2    # they leave the nest well fed: waiting takes time

# body
var vuln_shell := 0.30

# upkeep, energy per second
var up_base := 1.40
var up_eyes := 0.55
var up_legs := 0.65
var up_shell := 0.60
var up_fins := 0.55
var up_spikes := 0.75
var up_ant := 0.55

# food
var food_gain := 22.0
var food_spots := 11
var food_portions := 3
var see_food := 8.0
var smell_food := 1.4

# knowledge
var know_bog_risk := 14.0
var know_wind := 7.0
var know_gaze := 2.2
var know_gaze_eyes := 6.0
