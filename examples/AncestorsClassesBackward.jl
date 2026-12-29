# Ancestor Production System, using a class hierarchy of predicates and backward chaining
using Retiform

ruleset = Ruleset()

# mother and father are kinds of parent, and a parent is a kind of ancestor
@class ruleset ancestor ()
@class ruleset parent (ancestor)
@class ruleset mother (parent)
@class ruleset father (parent)

# An ancestor of a parent is an ancestor. Asked for the ancestors of _name, the rule finds
# their parents, which are mother and father facts, and asks for the ancestors of each
# parent in turn. A mother or father fact is an ancestor too, so a parent's parents are
# among their ancestors without a rule to say so.
@rule (find_ancestor, ruleset) begin
    ancestor(_name, _ancestor)     # _ancestor is an ancestor of _name
  <=
    parent(_name, _parent)         # _parent is a parent of _name
    ancestor(_parent, _ancestor)   # _ancestor is an ancestor of _parent
end

@facts (ancestor_facts, ruleset) begin
    mother(penelope, jessica)
    father(penelope, jeremy)
    mother(jessica, mary_elizabeth)
    father(jessica, homer)
    mother(jeremy, jenny)
    father(jeremy, steven)
    mother(steven, loree)
    father(steven, john)
    father(loree, jason)
    mother(homer, stephanie)
end

function main()
    println("Please enter the first name of a")
    println("person whose ancestors you would")
    println("like to find:")
    name = Symbol(readline())
    @inference begin
        activate(ruleset)
        # Ask for the ancestors of name. The answers are the bindings of _ancestor in the
        # facts that match the goal: the mother and father facts, and those the rule proved.
        answers = check(Pattern(:ancestor, (name, :_ancestor)))
        for bindings in answers
            println("$(bindings[:_ancestor]) is an ancestor of $name")
        end
        count(n, word) = n == 1 ? "1 $word" : "$n $(word)s"
        println("Found $(count(length(answers), "ancestor")) in " *
                "$(count(active_inference().cycle, "rule")) fired")
    end
end

# Run only when this file is run as a script, not when it is included
if abspath(PROGRAM_FILE) == @__FILE__
    greet()
    main()
end
