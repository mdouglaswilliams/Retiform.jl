# Simple Goal Test
using Retiform

ruleset = Ruleset()

# Someone is overworked if they are lecturing and marking practicals.
@rule (rule_1, ruleset) begin
    overworked(_name)
  <=
    lecturing(_name)
    marking_practicals(_name)
end

# Alison is lecturing if the month is February.
@rule (rule_2, ruleset) begin
    lecturing(alison)
  <=
    month(february)
end

# Someone is marking practicals if the month is February.
@rule (rule_3, ruleset) begin
    marking_practicals(_name)
  <=
    month(february)
end

# Someone is in a bad mood if they are overworked.
@rule (rule_4, ruleset) begin
    bad_mood(_name)
  <=
    overworked(_name)
end

# Someone is in a bad mood if they slept badly.
@rule (rule_5, ruleset) begin
    bad_mood(_name)
  <=
    slept_badly(_name)
end

# The weather is cold if the month is February.
@rule (rule_6, ruleset) begin
    weather(cold)
  <=
    month(february)
end

# The economy is bad if the year is 2023.
@rule (rule_7, ruleset) begin
    economy(bad)
  <=
    year(2023)
end

# The month is February and the year is 2023.
@facts (initial, ruleset) begin
    month(february)
    year(2023)
end

function main()
    @inference begin
        active_inference().trace = true
        activate(ruleset)
        graph_network("simple_goal_test.dot", title="Simple Goal Test Rule Network")
        # Prove that alison is in a bad mood. The result has the bindings of each answer,
        # and is empty if there is none.
        let result = @check bad_mood(alison)
            println("@check bad_mood(alison) = $result")
            if !isempty(result)
                println("Alison is in a bad mood,")
            else
                println("Alison is not (known to be) in a bad mood.")
            end
        end
        let result = @check bad_mood(bob)
            println("@check bad_mood(bob) = $result")
            if !isempty(result)
                println("Bob is in a bad mood,")
            else
                println("Bob is not (known to be) in a bad mood.")
            end
        end
    end
end

# Run only when this file is run as a script, not when it is included
if abspath(PROGRAM_FILE) == @__FILE__
    greet()
    @time main()
end
