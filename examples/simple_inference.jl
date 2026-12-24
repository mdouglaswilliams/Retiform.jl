# Wildcards and Variable Symbols
# The wildcard symbol is :_ and variable symbols are symbols that begin with an
# underscore followed by an identifier, for example: :_x and :_parent.

"Returns true when its argument is the wildcard symbol."
iswildcard(::Any) = false
iswildcard(x::Symbol) = x === :_

"Returns true when its argument is a variable symbol."
isvariable(::Any) = false
isvariable(x::Symbol) = !iswildcard(x) && string(x)[1] === '_'

# Facts
# A fact is represent by a nonempty tuple whose first element is a symbol that
# cannot be a wildcard or variable symbol. The rest of the elements must be
# either a Bool, Number, String, or Symbol (again not a wildcard or variable
# symbol).

"A Factoid is a nonempty tuple whose first element is a symbol."
Factoid = Tuple{Symbol, Vararg{Any}}

function Base.show(io::IO, fact::Factoid)
    print(io, "$(fact[1])($(join(fact[2:end], ", ")))")
end

"Returns true when its argument is a fact."
isfact(::Any) = false
isfact(x::Factoid) = !iswildcard(x[1]) && !isvariable(x[1]) &&
                     all(item->(isa(item, Bool) ||
                                isa(item, Number) ||
                                isa(item, String) ||
                                (isa(item, Symbol) &&
                                 !iswildcard(item) &&
                                 !isvariable(item))),
                         x[2:end])

"Working memory contains the asserted facts."
working_memory = Array{Factoid}(undef, 0)

"Asserts a fact into working memory."
function assert(fact::Factoid)
    if !(fact in working_memory)
        println("==> $fact")
        push!(working_memory, fact)
    end
    nothing
end

"Retracts a fact from working memory."
function retract(fact::Factoid)
    ndx = findfirst(item->(item == fact), working_memory)
    if !isnothing(ndx)
        println("<== $fact")
        deleteat!(working_memory, ndx)
    end
    nothing
end

# Patterns
# A pattern is used to match against asserted facts. It has the same format as a
# fact but may contain wildcard and variable symbols after the first symbol.

"Returns true when its argument is a pattern."
ispattern(::Any) = false
ispattern(x::Factoid) = !iswildcard(x[1]) && !isvariable(x[1]) &&
                        all(item->(isa(item, Bool) ||
                                   isa(item, Number) ||
                                   isa(item, String) ||
                                   isa(item, Symbol)),
                            x[2:end])

# Bindings
# Bindings are stored as immutable dictionaries, which are implemented as
# immutable linked lists.
#
# An empty set of bindings is created using Bindings(). To extend the bindings
# use Base.ImmutableDict(<bindings>, <key> => <value>), where <key> is the
# variable symbol. Note that - as far as I can tell - this is undocumented
# behavior of the Base.ImmutableDict type.
#
# Use keys(<bindings>) to return the variables in <bindings> and use
# values(<bindings>) to return the values in <bindings>.

Bindings = Base.ImmutableDict{Symbol, Any}

# Unify
# The unification algorithm is the heart of the inference engine. It matches
# a pattern against a fact and returns a list of unifying bindings or false if
# none exist.

"""Matches the pattern to the fact under the given bindings and returns a new 
extended set of binding if there a match and false otherwise."""
function unify(pattern::Factoid, fact::Factoid, bindings::Bindings)
    if pattern[1] !== fact[1] ||
       length(pattern) !== length(fact)
        return false
    end
    for (pitem, fitem) in zip(pattern[2:end], fact[2:end])
        isa(pitem, Bool) && isa(fitem, Bool) && pitem === fitem && continue
        isa(pitem, Number) && isa(fitem, Number) && pitem == fitem && continue
        isa(pitem, String) && isa(fitem, String) && pitem == fitem && continue
        iswildcard(pitem) && continue
        if isvariable(pitem)
            if haskey(bindings, pitem)
                typeof(bindings[pitem]) === typeof(fitem) && bindings[pitem] == fitem && continue
                return false
            else
                # I'm not sure why Bindings(...) doesn't work here, but neither
                # does Base.ImmutableDict{Symbol, Any}(...).
                bindings = Base.ImmutableDict(bindings, pitem => fitem)
                continue
            end
        end
        isa(pitem, Symbol) && isa(fitem, Symbol) && pitem === fitem && continue
        return false
    end
    bindings
end

"""Returns the facts from working memory that match pattern and their unifying
bindings as an array of fact / bindings tuples."""
function match_facts(pattern::Factoid, bindings::Bindings)
    results = Array{Tuple{Factoid, Bindings}}(undef, 0)
    for fact in working_memory
        new_bindings = unify(pattern, fact, bindings)
        if new_bindings !== false
            push!(results, (fact, new_bindings))
        end
    end
    results
end

"Returns a list of facts and bindings that match a list of patterns."
function match_patterns(patterns::Array{Factoid}, bindings::Bindings)
    if isempty(patterns)
        return [([], bindings)]
    end
    results = Array{Tuple{Array{Factoid}, Bindings}}(undef, 0)
    first_matches = match_facts(patterns[1], bindings)
    for first_match in first_matches
        rest_matches = match_patterns(patterns[2:end], first_match[2])
        append!(results, [([first_match[1], rest_match[1]...], rest_match[2])
                          for rest_match in rest_matches])
    end
    results
end

# Rules
# A rule has a name, a list of preconditions that must be met for the rule to
# be eligible to fire, and a function to call when the rule is fired. A rule
# instance represents a rule that is eligible to fire with the facts that
# matched its preconditions and the variable bindings.

struct Rule
    name::Symbol
    preconditions::Vector{Factoid}
    action::Function
end

struct Rule_Instance
    rule::Rule
    facts::Vector{Factoid}
    bindings::Bindings
end

"Return the rule instances that are eligible to fire, i.e., the agenda."
function match_rules()
    results = Array{Rule_Instance}(undef, 0)
    for rule in rules
        append!(results, [Rule_Instance(rule, rule_match[1], rule_match[2])
                          for rule_match in match_patterns(rule.preconditions, Bindings())])
    end
    results
end

"""Store the currently executing rule instance so the rule has access to the
matched facts for retraction."""
rule_instance = nothing

"Run the toy inference system."
function run()
    while true
        rule_instances = match_rules()
        if isempty(rule_instances)
            break
        end
        # Simply select the first rule instance.
        global rule_instance = rule_instances[1]
        rule = rule_instance.rule
        # And, execute it.
        println("=== Fire $(rule.name): $(rule_instance.bindings)")
        rule.action(values(rule_instance.bindings)...)
    end
end

"A list of the rules for the toy ancestor program."
rules = [Rule(:print_ancestors,
              [(:request, :_name),
               (:parents, :_name, :_mother, :_father)],
              function (father, mother, name)
                  if mother !== false
                      println("$mother is an ancestor via $name")
                      assert((:request, mother))
                  end
                  if father !== false
                      println("$father is an ancestor via $name")
                      assert((:request, father))
                  end
                  retract(rule_instance.facts[1])
             end),
         Rule(:start,
              [],
              function ()
                  println("Please enter the first name of a")
                  println("person whose ancestors you would")
                  println("like to find:")
                  name = readline()
                  if isempty(name)
                      exit()
                  end
                  assert((:request, Symbol(name)))
              end)]

# Assertions for the toy ancestor program.
assert((:parents, :penelope, :jessica, :jeremy))
assert((:parents, :jessica, :mary_elizabeth, :homer))
assert((:parents, :jeremy, :jenny, :steven))
assert((:parents, :steven, :loree, :john))
assert((:parents, :loree, false, :jason))
assert((:parents, :homer, :stephanie, false))

run()
