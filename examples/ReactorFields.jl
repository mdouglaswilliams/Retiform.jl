# Reactor accident diagnosis, with named fields
#
# A translation of a sample OPS5 program by Michael Mauldin (3/23/84), whose rules are
# based on Nelson, William R., "REACTOR: An Expert System for Diagnosis and Treatment of
# Nuclear Reactor Accidents," Proceedings of AAAI 1982.
#
# The program runs in four phases, which the goal of the task fact selects: it asks for
# readings (input), classifies them as low/nominal/high or decreasing/steady/increasing
# (classify), diagnoses the accident (diagnose), and answers questions about how it got
# there (explain).
#
# OPS5's working memory elements become facts with fields. Each OPS5 `literalize` becomes
# a template, whose defaults of nothing stand for OPS5's nil, and attribute names such as
# raw-value become raw_value. OPS5's `modify` becomes @modify.
#
# The OPS5 program relies on the LEX strategy to run a more specific rule before a more
# general one that matches the same facts: classify-low before classify-nominal, and every
# rule of a phase before the rule that ends it. Here, priorities give the same order.
using Retiform

reactor = Ruleset()

# Priorities: a rule that classifies a reading the other rules didn't runs after them, and
# a rule that moves to the next phase runs after every other rule of its phase.
const FALLBACK = -5
const NEXT_PHASE = -10

@template reactor fact(system, name=nothing, value=nothing, trend=nothing, status=nothing,
                       raw_value=nothing, change=nothing)
@template reactor task(goal, subgoal=nothing, query=nothing)
@template reactor accident(id, type=nothing)
# OPS5 keeps a trace's words in the vector attribute elt, such as
# "rule-1 used pcs pressure decreasing". Here they are fields: rule, system, name, and value.
@template reactor trace(rule, system, value, name=nothing)

# ------------------------------------------------------------------------------
# Reading the user's input
# ------------------------------------------------------------------------------

# Print the prompt and return the line the user enters, without its newline. Throw an
# error at the end of the input.
function ask(prompt)
    print(prompt)
    line = readline(keep=true)
    isempty(line) && error("no more input")
    return strip(line)
end

# Ask until the user enters a number
function ask_number(prompt)
    while true
        answer = ask(prompt)
        number = something(tryparse(Int, answer), tryparse(Float64, answer), Some(nothing))
        isnothing(number) || return number
        println("Please enter a number.")
    end
end

# Ask until the user enters one of the choices
function ask_choice(prompt, choices)
    while true
        answer = Symbol(ask(prompt))
        answer in choices && return answer
        println("Please enter one of: ", join(choices, ", "), ".")
    end
end

# Return the first word the user enters as a symbol, or :none for an empty line or the end
# of the input, as OPS5's (acceptline none) does
function ask_query(prompt)
    print(prompt)
    words = split(readline())
    return isempty(words) ? :none : Symbol(first(words))
end

# ------------------------------------------------------------------------------
# Facts
# ------------------------------------------------------------------------------

@facts (reactor_facts, reactor) begin
    fact(system=containment, name=pressure, trend=unknown)
    fact(system=containment, name=radiation, value=unknown)
    fact(system=feedwater, name=flow, value=unknown)
    fact(system=pcs, name=pressure, trend=unknown)
    fact(system=pcs, name=temperature, trend=unknown)
    fact(system=sg, name=level, trend=unknown)
    fact(system=steam, name=flow, value=unknown)
    fact(system=hpis, status=unknown)
end

# ------------------------------------------------------------------------------
# Input
# ------------------------------------------------------------------------------

# Start the diagnosis
@rule (start, reactor) begin
  =>
    println()
    id = Symbol(ask("Enter id number for this run:  "))
    @posit accident(id=$id)
    @posit task(goal=input)
    println()
end

# Get numeric values for variables that require a high/steady/low determination. Store
# them in the raw_value field.
@rule (get_value, reactor) begin
    task(goal=input)
    _fact = fact(system=_system, name=_name, value=unknown, raw_value=nothing)
  =>
    value = ask_number("Enter value for $_system $_name [1..100]: ")
    @modify _fact raw_value=$value
end

# Get old and new values for variables which have a trend increasing/decreasing/steady.
# Store the difference in the change field.
@rule (get_trend, reactor) begin
    task(goal=input)
    _fact = fact(system=_system, name=_name, trend=unknown, change=nothing)
  =>
    old = ask_number("Enter old value for $_system $_name [1..100]: ")
    new = ask_number("Enter new value for $_system $_name [1..100]: ")
    @modify _fact change=$(new - old)
end

# Get the status for systems
@rule (get_status, reactor) begin
    task(goal=input)
    _fact = fact(system=_system, name=nothing, status=unknown)
  =>
    status = ask_choice("Enter value for $_system [on, off]: ", (:on, :off))
    @modify _fact status=$status
end

# After all variables requiring user input have been set, set the goal to classify the
# inputs in terms of low/high/nominal, increasing/decreasing/steady.
@rule (end_of_input, reactor, priority = NEXT_PHASE) begin
    _task = task(goal=input)
  =>
    @modify _task goal=classify
    println()
    println("Starting classification...")
end

# ------------------------------------------------------------------------------
# Classification
# ------------------------------------------------------------------------------

# The next three rules set the value field based on the raw numeric value. Rather than
# define various nominal values, the program uses a dimensionless numeric scale where 1-32
# are low, 33-66 are nominal, and 67-100 are high.
#
# Every fact has a raw_value and a change field, which are nothing unless the user entered
# them, so the constraints on them check for nothing first.

@rule (classify_low, reactor) begin
    task(goal=classify)
    _fact = fact(system=_system, name=_name, value=unknown,
                 raw_value=_raw:(!isnothing(_raw) && _raw < 33))
  =>
    @modify _fact value=low
    println("Rule classify-low concludes that $_system $_name is low")
end

@rule (classify_high, reactor) begin
    task(goal=classify)
    _fact = fact(system=_system, name=_name, value=unknown,
                 raw_value=_raw:(!isnothing(_raw) && _raw > 66))
  =>
    @modify _fact value=high
    println("Rule classify-high concludes that $_system $_name is high")
end

@rule (classify_nominal, reactor, priority = FALLBACK) begin
    task(goal=classify)
    _fact = fact(system=_system, name=_name, value=unknown)
  =>
    @modify _fact value=nominal
    println("Rule classify-nominal concludes that $_system $_name is nominal")
end

# The next three rules classify a trend. If the change from the old value to the new one is
# 3 units or less, the variable is labelled steady, otherwise it is marked as either
# increasing or decreasing.

@rule (classify_decreasing, reactor) begin
    task(goal=classify)
    _fact = fact(system=_system, name=_name, trend=unknown,
                 change=_change:(!isnothing(_change) && _change < -3))
  =>
    @modify _fact trend=decreasing
    println("Rule classify-decreasing concludes that $_system $_name is decreasing")
end

@rule (classify_increasing, reactor) begin
    task(goal=classify)
    _fact = fact(system=_system, name=_name, trend=unknown,
                 change=_change:(!isnothing(_change) && _change > 3))
  =>
    @modify _fact trend=increasing
    println("Rule classify-increasing concludes that $_system $_name is increasing")
end

@rule (classify_steady, reactor, priority = FALLBACK) begin
    task(goal=classify)
    _fact = fact(system=_system, name=_name, trend=unknown)
  =>
    @modify _fact trend=steady
    println("Rule classify-steady concludes that $_system $_name is steady")
end

# After all variables have been classified, start the diagnosis
@rule (start_diagnosis, reactor, priority = NEXT_PHASE) begin
    _task = task(goal=classify)
  =>
    @modify _task goal=diagnose
    println()
    println("Starting diagnosis...")
end

# ------------------------------------------------------------------------------
# Diagnosis
# ------------------------------------------------------------------------------

# PCS integrity challenged?
@rule (rule_1, reactor) begin
    task(goal=diagnose)
    fact(system=pcs, name=pressure, trend=decreasing)
    fact(system=hpis, status=on)
  =>
    @posit fact(system=pcs, name=integrity, status=challenged)
    println("Rule 1 concludes:    pcs integrity challenged")
    @posit trace(rule=rule_1, system=pcs, name=pressure, value=decreasing)
    @posit trace(rule=rule_1, system=hpis, value=on)
end

# Heat transfer inadequate?
@rule (rule_2, reactor) begin
    task(goal=diagnose)
    fact(system=pcs, name=temperature, trend=increasing)
  =>
    @posit fact(system=pcs, name=heat_transfer, status=inadequate)
    println("Rule 2 concludes:    pcs heat-transfer inadequate")
    @posit trace(rule=rule_2, system=pcs, name=temperature, value=increasing)
end

# SG inventory inadequate?
@rule (rule_3, reactor) begin
    task(goal=diagnose)
    fact(system=sg, name=level, trend=decreasing)
  =>
    @posit fact(system=sg, name=inventory, status=inadequate)
    println("Rule 3 concludes:    sg inventory inadequate")
    @posit trace(rule=rule_3, system=sg, name=level, value=decreasing)
end

# Containment integrity challenged?
#
# As in the OPS5 program, this rule tests the value of containment pressure, but the start
# rule gives containment pressure a trend instead of a value, so the rule never runs.
@rule (rule_4, reactor) begin
    task(goal=diagnose)
    fact(system=containment, name=radiation, value=high)
    fact(system=containment, name=pressure, value=high)
  =>
    @posit fact(system=containment, name=integrity, status=challenged)
    println("Rule 4 concludes:    containment integrity challenged")
    @posit trace(rule=rule_4, system=containment, name=radiation, value=high)
    @posit trace(rule=rule_4, system=containment, name=pressure, value=high)
end

# Loss of feedwater?
@rule (rule_5, reactor) begin
    _task = task(goal=diagnose)
    _accident = accident(id=_)
    fact(system=pcs, name=heat_transfer, status=inadequate)
    fact(system=feedwater, name=flow, value=low)
  =>
    @modify _accident type=loss_of_feedwater
    println("Rule 5 concludes accident is loss of feedwater")
    @modify _task goal=explain
    @posit trace(rule=rule_5, system=pcs, name=heat_transfer, value=inadequate)
    @posit trace(rule=rule_5, system=feedwater, name=flow, value=low)
end

# Loss of feedwater?
@rule (rule_6, reactor) begin
    _task = task(goal=diagnose)
    _accident = accident(id=_)
    fact(system=sg, name=inventory, status=inadequate)
    fact(system=feedwater, name=flow, value=low)
  =>
    @modify _accident type=loss_of_feedwater
    println("Rule 6 concludes accident is loss of feedwater")
    @modify _task goal=explain
    @posit trace(rule=rule_6, system=sg, name=inventory, value=inadequate)
    @posit trace(rule=rule_6, system=feedwater, name=flow, value=low)
end

# Loss of coolant?
@rule (rule_7, reactor) begin
    _task = task(goal=diagnose)
    _accident = accident(id=_)
    fact(system=pcs, name=integrity, status=challenged)
    fact(system=containment, name=integrity, status=challenged)
  =>
    @modify _accident type=loca
    println("Rule 7 concludes accident is loss of coolant")
    @modify _task goal=explain
    @posit trace(rule=rule_7, system=pcs, name=integrity, value=challenged)
    @posit trace(rule=rule_7, system=containment, name=integrity, value=challenged)
end

# Steam generator tube rupture?
@rule (rule_8, reactor) begin
    _task = task(goal=diagnose)
    _accident = accident(id=_)
    fact(system=pcs, name=integrity, status=challenged)
    fact(system=sg, name=level, trend=increasing)
  =>
    @modify _accident type=sg_tube_rupture
    println("Rule 8 concludes accident is steam generator tube rupture")
    @modify _task goal=explain
    @posit trace(rule=rule_8, system=pcs, name=integrity, value=challenged)
    @posit trace(rule=rule_8, system=sg, name=level, value=increasing)
end

# Steam line break?
@rule (rule_9, reactor) begin
    _task = task(goal=diagnose)
    _accident = accident(id=_)
    fact(system=sg, name=inventory, status=inadequate)
    fact(system=steam, name=flow, value=high)
  =>
    @modify _accident type=steam_line_break
    println("Rule 9 concludes accident is steam line break")
    @modify _task goal=explain
    @posit trace(rule=rule_9, system=sg, name=inventory, value=inadequate)
    @posit trace(rule=rule_9, system=steam, name=flow, value=high)
end

@rule (no_diagnosis, reactor, priority = NEXT_PHASE) begin
    _task = task(goal=diagnose)
  =>
    println("No diagnosis")
    @modify _task goal=explain
end

# ------------------------------------------------------------------------------
# Explanation
# ------------------------------------------------------------------------------

# Get a single word from the user, and then reply to the words we recognize:
#
# facts:       prints the facts used during diagnosis
# high:        prints variables which are high
# low:         prints variables which are low
# nominal:     prints variables which are nominal
# increasing:  prints variables which are increasing
# decreasing:  prints variables which are decreasing
# steady:      prints variables which are steady
#
# An empty line, or none, ends the questions.

@rule (start_questions, reactor) begin
    _task = task(goal=explain, subgoal=nothing)
  =>
    @modify _task subgoal=prompt
    println()
    println("Starting explanations")
end

@rule (get_user_query, reactor) begin
    _task = task(goal=explain, subgoal=prompt)
  =>
    query = ask_query("Explanations [facts, high/low, none]: ")
    @modify _task subgoal=reply query=$query
end

# Print a line for each trace
@rule (explain_facts, reactor) begin
    task(goal=explain, subgoal=reply, query=facts)
    _trace = trace(rule=_rule, system=_system, value=_value)
  =>
    words = filter(!isnothing, (_rule, :used, _system, _trace[:name], _value))
    println("    Fact used: ", join(words, " "))
end

# Print system values
@rule (explain_value, reactor) begin
    task(goal=explain, subgoal=reply, query=_type)
    fact(system=_system, name=_name, raw_value=_value, value=_type)
  =>
    println("    $_type: $_system $_name $_value")
end

# Print trends
@rule (explain_trends, reactor) begin
    task(goal=explain, subgoal=reply, query=_type)
    fact(system=_system, name=_name, change=_change, trend=_type)
  =>
    println("    $_type: $_system $_name changed $_change")
end

# Having answered the query, set up to ask for another
@rule (finish_this_query, reactor, priority = NEXT_PHASE) begin
    _task = task(goal=explain, subgoal=reply, query=_query !== :none)
  =>
    @modify _task subgoal=prompt
end

# No more queries, mark the task finished
@rule (quit, reactor, priority = NEXT_PHASE) begin
    _task = task(goal=explain, subgoal=reply, query=none)
  =>
    @modify _task goal=finished
end

function main()
    @inference begin
        activate(reactor)
        start_inference()
    end
end

# Run only when this file is run as a script, not when it is included
if abspath(PROGRAM_FILE) == @__FILE__
    greet()
    main()
end
