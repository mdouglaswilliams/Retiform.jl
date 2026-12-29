# Ancestor Production System, using a class hierarchy of predicates
using Retiform

ruleset = Ruleset()

# mother and father are kinds of parent, and a parent is a kind of ancestor
@class ruleset ancestor ()
@class ruleset parent (ancestor)
@class ruleset mother (parent)
@class ruleset father (parent)

@rule (initialize, ruleset) begin
  =>
    println("Please enter the first name of a")
    println("person whose ancestors you would")
    println("like to find:")
    @posit request($(Symbol(readline())))
end

# An ancestor of a parent is an ancestor. A mother or father fact matches both patterns:
# ancestor(_parent, _ancestor) as an ancestor, and parent(_name, _parent) as a parent.
@rule (find_ancestor, ruleset) begin
    ancestor(_parent, _ancestor)   # _ancestor is an ancestor of _parent
    parent(_name, _parent)         # _parent is a parent of _name
  =>
    @posit ancestor(_name, _ancestor)
end

# Print the ancestors after they have all been found. The mother and father facts are
# printed too, as they are ancestor facts.
@rule (print_ancestor, ruleset, priority = -10) begin
    request(_name)
    _ancestor = ancestor(_name, _person)
  =>
    println("$_person is an ancestor of $_name ($(_ancestor.fact.predicate))")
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
    @inference begin
        activate(ruleset)
        start_inference()
    end
end

# Run only when this file is run as a script, not when it is included
if abspath(PROGRAM_FILE) == @__FILE__
    greet()
    main()
end
