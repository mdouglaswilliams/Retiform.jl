#   ____      _   _  __                         _ _   |  Retiform.jl
#  |  _ \ ___| |_(_)/ _| ___  _ __ _ __ ___    (_) |  |  
#  | |_) / _ \ __| | |_ / _ \| '__| '_ ` _ \   | | |  |  M. Douglas Williams
#  |  _ <  __/ |_| |  _| (_) | |  | | | | | |_ | | |  |  and other contributors
#  |_| \_\___|\__|_|_|  \___/|_|  |_| |_| |_(_)/ |_|  |  
#                                            |__/   
# A Hybrid Forward and Backward Chaining Rule-Based Inference Engine and Language in Julia
#
# Licensed under the MIT License. See LICENSE.md file in the project root for full license
# information.

"""
    const operator_symbols

List of operator symbols. For now we want comparison operators and basic Boolean
operators. We may want to add other operators later.
"""
const operator_symbols =
    [:(==), :(===), :(!=), :(!==),
     :(<), :(<=), :(≤),
     :(>), :(>=), :(≥),
     :(&&), :(||)
    ]

"""
    const existential_symbols

The existentials of the rule language, each mapped to the existential the engine uses.
`notany` is another name for `no`.
"""
const existential_symbols =
    Dict(:no => :no, :notany => :no, :any => :any, :all => :all, :notall => :notall)

"""
    is_operator(symbol)::Bool

Returns true if `symbol` is an operator.
"""
is_operator(symbol)::Bool = symbol in operator_symbols

"""
    count_operators(::Any)

Returns 0 for non-Expr arguments.
"""
count_operators(::Any) = 0


"""
    count_operators(expr::Expr)

Returns the count of the operators for Expr arguments.

For Exprs found in rule patterns, we are interested in calls and comparisons.
Calls can either be a constraint function (:(...)), a pattern - including
existential patterns, or (recursively) a known operator. A comparison is a
sequence of comparisons.
"""
function count_operators(expr::Expr)
    # Calls
    if expr.head === :call
        # Constraint function
        if expr.args[1] === :(:)
            # expr.args[2] should be a variable
            return count_operators(expr.args[3])
        end
        # Operator (within a constraint function)
        if is_operator(expr.args[1])
            return 1 + sum(count_operators, expr.args)
        end
        # Existential pattern
        if haskey(existential_symbols, expr.args[1])
            return count_operators(expr.args[2])
        end
        # Pattern (probably)
        return sum(count_operators, expr.args)
    end
    # comparisons
    if expr.head === :comparison
        # Chained comparisons
        return (length(expr.args) - 1) ÷ 2 +
               sum(count_operators, expr.args[1:2:end])
    end
    # Boolean operators
    if expr.head in (:&&, :||)
        return 1 + sum(count_operators, expr.args)
    end
    # All other Exprs
    return 0
end


"""
    abstract type AbstractRule

This is the Julia equivalent of a forward declaration of the type Rule. This
is required because Ruleset and Rule have mutually recursive declarations.
"""
abstract type AbstractRule end

"""
    struct Ruleset

# Fields
- `name::Union{Symbol, Nothing}`: the name of the ruleset or nothing
- `rules::Vector{Rule}`: the list of rules in the ruleset
- `facts::Vector{Fact}`: the list of initial facts in the ruleset
- `templates::Dict{Symbol, Template}`: the templates of the ruleset, by predicate
- `classes::OrderedDict{Symbol, Vector{Symbol}}`: the direct superclasses of each class
  declared with [`@class`](@ref), in the order they were declared

# Notes
- We now allow unnamed rulesets when name is nothing. We need to make sure this
doesn't affect any functionality, particularly any trace data.
"""
struct Ruleset
    name::Union{Symbol, Nothing}
    rules::Vector{AbstractRule}
    facts::Vector{Fact}
    templates::Dict{Symbol, Template}
    classes::OrderedDict{Symbol, Vector{Symbol}}
end

"""
    Ruleset()

Return a new unnamed Ruleset that is initially empty.
"""
Ruleset() = Ruleset(nothing)

"""
    Ruleset(name::Symbol)

Return a new Ruleset with the given `name` that is initially empty.
"""
Ruleset(name::Union{Symbol, Nothing}) =
    Ruleset(name, AbstractRule[], Fact[], Dict{Symbol, Template}(),
            OrderedDict{Symbol, Vector{Symbol}}())

# We may want to move this

"""
Enumeration of constraint classifications

    NO_VARIABLES = 1
    LOCAL_VARIABLES = 2
    GLOBAL_VARIABLES = 3

The constraint classification is used to determine whether to check the
constraint in the match node (`NO_VARIABLES` and `LOCAL_VARIABLES`) or the join
node (`GLOBAL_VARIABLES`). See [`classify_constraint`](@ref).
"""
@enum ConstraintClassification begin
    NO_VARIABLES = 1
    LOCAL_VARIABLES = 2
    GLOBAL_VARIABLES = 3
end

@doc "A constraint that uses no variables." NO_VARIABLES
@doc "A constraint that only uses variables of its own clause." LOCAL_VARIABLES
@doc "A constraint that uses variables of earlier clauses." GLOBAL_VARIABLES

"""
    classify_constraint(constraint::Expr, variables::Vector{Symbol})

Returns the constraint classification of `constraint` given a list of local
variables. NO_VARIABLES is only returned if the constraint expression does not
contain any variables.
"""
function classify_constraint(constraint::Expr, variables::Vector{Symbol})
    classification = NO_VARIABLES
    for arg in constraint.args
        if isvariable(arg)
            classification = max(classification,
                                 arg ∈ variables ? LOCAL_VARIABLES
                                                 : GLOBAL_VARIABLES)
        elseif isa(arg, Expr)
            classification = max(classification,
                                 classify_constraint(arg, variables))
        end
    end
    return classification
end

"""
    constraint_variables(constraint)

Return the variables that `constraint` uses, in the order they first appear.
"""
constraint_variables(constraint) = constraint_variables!(Symbol[], constraint)

function constraint_variables!(variables::Vector{Symbol}, expr)
    if isvariable(expr)
        union!(variables, [expr])
    elseif isa(expr, Expr)
        for arg in expr.args
            constraint_variables!(variables, arg)
        end
    end
    return variables
end

"""
    struct Clause

A clause is the parsed information from a single rule precondition.

# Fields
- `goal::Bool`: true if this is a goal clause
- `variable::Union{Symbol, Nothing}`: assertion variable or nothing
- `existential::Union{Symbol, Nothing}`: existential symbol or nothing
- `pattern::Pattern`: full pattern, including any constraints
- `match_pattern::Pattern`: match pattern for unification
- `match_variables::Vector{Symbol}`: variables in the match pattern, starting with any
  assertion variable
- `match_constraints::Vector{Expr}`: match constraints
- `match_functions::Vector{Expr}`: functions implementing match constraints, which take
  the bindings of a match. See [`constraint_function`](@ref Retiform.constraint_function).
- `join_variables::Vector{Symbol}`: the action variables of this and earlier clauses,
  followed by any other match variables of this clause
- `join_constraints::Vector{Expr}`: join constraints
- `join_functions::Vector{Expr}`: functions implementing join constraints, which take
  the bindings of a joined match
- `action_variables::Vector{Symbol}`: arguments for the action function, which are the
  variables of every clause that is not existential. All the clauses of a rule share this
  list.
"""
struct Clause
    goal::Bool
    variable::Union{Symbol, Nothing}
    existential::Union{Symbol, Nothing}
    pattern::Pattern
    match_pattern::Pattern
    match_variables::Vector{Symbol}
    match_constraints::Vector{Expr}
    match_functions::Vector{Expr}
    join_variables::Vector{Symbol}
    join_constraints::Vector{Expr}
    join_functions::Vector{Expr}
    action_variables::Vector{Symbol}
end

"""
    struct Precondition

A precondition is a compiled rule precondition including constraint functions.

# Fields
- `clause::Clause`: the clause specifying the precondition
- `goal::Bool`: true if this is a goal of a backward chaining rule
- `variable::Union{Symbol, Nothing}`: the assertion variable or nothing
- `existential::Union{Symbol, Nothing}`: the existential identifier or nothing
- `match_pattern::Pattern`: the extracted match pattern for the precondition
- `match_functions::Vector{Function}`: the constraint functions for the match node
- `join_functions::Vector{Function}`: the constraint functions for the join node
- `argument_kinds::Vector{UInt8}`: the kind of each argument of the match pattern, for
  [`unify`](@ref Retiform.unify)
"""
struct Precondition
    clause::Clause
    goal::Bool
    variable::Union{Symbol, Nothing}
    existential::Union{Symbol, Nothing}
    match_pattern::Pattern
    match_functions::Vector{Function}
    join_functions::Vector{Function}
    argument_kinds::Vector{UInt8}
end

"Combine `clause` with its compiled constraint functions."
Precondition(clause::Clause, match_functions, join_functions) =
    Precondition(clause, clause.goal, clause.variable, clause.existential,
                 clause.match_pattern, match_functions, join_functions,
                 argument_kinds(clause.match_pattern))

"""
    compute_specificity(preconditions::Vector{Precondition})

Return the specificity of a rule with `preconditions`: the number of preconditions, plus
the number of operators in their constraints, plus the number of distinct variables. See
[`count_operators`](@ref).
"""
function compute_specificity(preconditions::Vector{Precondition})
    n_operators = 0
    symbol_set = Set(Symbol[])
    for precondition in preconditions
        clause = precondition.clause
        union!(symbol_set, clause.match_variables)
        union!(symbol_set, clause.join_variables)
        n_operators += sum(count_operators, clause.match_constraints, init=0)
        n_operators += sum(count_operators, clause.join_constraints, init=0)
    end
    return length(preconditions) + n_operators + length(symbol_set)
end

"""
    struct Rule

Represents a rule in a ruleset.

# Fields
- `name::Symbol`: the name of the rule
- `ruleset::Ruleset`: the ruleset the rule is part of
- `direction::Symbol`: one of :forward or :backward
- `pragmas::IdDict{Symbol, Any}`: a dictionary of rule pragmas
- `preconditions::Vector{Precondition}`: a list of the rule preconditions
- `action::Union{Function, Nothing}`: the function implementing the rule action, or nothing
  if the rule has no actions
- `priority::Int64`: the rule priority
- `specificity::Int64`: the specificity measure for the rule
- `order::Int64`: the position of the rule in its ruleset, starting at 1

# Notes
- We are storing the ruleset but we haven't needed it for anything so far.
"""
struct Rule <: AbstractRule
    name::Symbol
    ruleset::Ruleset
    direction::Symbol
    pragmas::IdDict{Symbol, Any}
    preconditions::Vector{Precondition}
    action::Union{Nothing, Function}
    priority::Int64
    specificity::Int64
    order::Int64
end

"Apply the rule action to the arguments."
apply(rule::Rule, args::Vector) = rule.action(args...)

"""
Add a rule to a ruleset. If the ruleset already has a rule with the same name, the new rule
replaces it and keeps its position.
"""
function addRule!(name::Symbol,
                  ruleset::Ruleset,
                  pragmas::IdDict{Symbol, Any},
                  preconditions::Vector{Precondition},
                  action::Union{Nothing, Function})
    priority = get(pragmas, :priority, 0)
    specificity = compute_specificity(preconditions)
    index = findfirst(rule -> rule.name === name, ruleset.rules)
    order = isnothing(index) ? length(ruleset.rules) + 1 : index
    rule = Rule(name,
                ruleset,
                length(preconditions) > 0 && preconditions[1].goal ? :backward : :forward,
                pragmas,
                preconditions,
                action,
                priority,
                specificity,
                order)
    if isnothing(index)
        push!(ruleset.rules, rule)
    else
        ruleset.rules[index] = rule
    end
    return nothing
end

# Parsing

"""
    split_constraint(expr)

Split `<variable>:<constraint>` into its variable and constraint, or return `nothing` if
`expr` does not have that form.

A colon binds more tightly than a comparison, so `_x:_x > 3` is parsed as `(_x:_x) > 3`. The
colon is therefore found in the leftmost operand.
"""
split_constraint(::Any) = nothing
function split_constraint(expr::Expr)
    if expr.head === :call && expr.args[1] === :(:)
        length(expr.args) == 3 && isvariable(expr.args[2]) || return nothing
        return (expr.args[2], expr.args[3])
    elseif expr.head === :call && length(expr.args) == 3 &&
           isa(expr.args[1], Symbol) && Base.isoperator(expr.args[1])
        ndx = 2
    elseif expr.head in (:comparison, :&&, :||)
        ndx = 1
    else
        return nothing
    end
    split = split_constraint(expr.args[ndx])
    isnothing(split) && return nothing
    variable, operand = split
    constraint = copy(expr)
    constraint.args[ndx] = operand
    return (variable, constraint)
end

"""
    parse_argument(arg)

Return the match argument and the constraint, or `nothing`, for a pattern argument.
"""
function parse_argument(arg)
    isa(arg, Union{Nothing, Number, String, Symbol}) && return (arg, nothing)
    # <variable>:<constraint>
    split = split_constraint(arg)
    if !isnothing(split)
        isa(split[2], Expr) ||
            throw(ArgumentError("Constraint must be an expression, given $arg"))
        return split
    end
    # A comparison constrains its first operand, or else its only variable
    operands = Any[]
    if isa(arg, Expr) && arg.head === :call && length(arg.args) == 3 &&
       is_operator(arg.args[1])
        isvariable(arg.args[2]) && return (arg.args[2], arg)
        operands = arg.args[2:3]
    elseif isa(arg, Expr) && arg.head === :comparison
        operands = arg.args[1:2:end]
    end
    variables = filter(isvariable, operands)
    length(variables) == 1 && return (variables[1], arg)
    throw(ArgumentError("Unknown pattern argument $arg"))
end

"""
    split_fields(expr)

Return the field names and the argument expressions of the call `expr`, such as
`p(a, b)` or `person(name=bob, age=42)`. The names are `nothing` if the arguments are
positional. Fields may also follow a semicolon, as in `person(; name=bob)`, but arguments
cannot be both positional and fields, and each field can only be given once.
"""
function split_fields(expr::Expr)
    args = expr.args[2:end]
    # Fields after a semicolon are in a :parameters expression, which comes first. It
    # can only hold fields: p(; age) would otherwise become p(age).
    parameters = !isempty(args) && Meta.isexpr(args[1], :parameters)
    if parameters
        args = vcat(args[2:end], args[1].args)
    end
    parameters || any(arg -> Meta.isexpr(arg, :kw), args) || return (nothing, args)
    all(arg -> Meta.isexpr(arg, :kw) && isa(arg.args[1], Symbol), args) ||
        throw(ArgumentError("Expected positional arguments or fields such as " *
                            "name=value, but not both, given $expr"))
    names = Symbol[arg.args[1] for arg in args]
    allunique(names) ||
        throw(ArgumentError("Each field can only be given once, given $expr"))
    return (names, Any[arg.args[2] for arg in args])
end

"""
    parse_pattern(expr)

Return the full pattern for `expr`, whose arguments or fields may include constraints. The
name `nothing` becomes the value `nothing`.
"""
function parse_pattern(expr)
    isa(expr, Expr) && expr.head === :call &&
        isa(expr.args[1], Symbol) && Base.isidentifier(expr.args[1]) ||
        throw(ArgumentError("Expected a pattern, given $expr"))
    names, args = split_fields(expr)
    return Pattern(expr.args[1],
                   make_arguments(names, (arg === :nothing ? nothing : arg for arg in args)))
end

"""
    make_arguments(names, values)

Return `values` as positional arguments if `names` is `nothing`, or else as fields with
those names.
"""
make_arguments(::Nothing, values) = Tuple(values)
make_arguments(names, values) = NamedTuple{Tuple(names)}(Tuple(values))

"Return the symbol and value expression for a pragma, `<symbol> = <value>`."
function parse_pragma(expr)
    isa(expr, Expr) && expr.head in (:(=), :kw) && isa(expr.args[1], Symbol) ||
        throw(ArgumentError("Malformed pragma, given $expr"))
    return expr.args[1] => expr.args[2]
end

"""
    parse_clause(expr, goal::Bool, action_variables::Vector{Symbol})

Return the `Clause` for a rule precondition. Its variables are added to `action_variables`,
the cumulative arguments for the action function, unless it is existential.
"""
function parse_clause(expr, goal::Bool, action_variables::Vector{Symbol})
    variable = nothing
    existential = nothing
    if isa(expr, Expr) && expr.head === :call && haskey(existential_symbols, expr.args[1])
        # <existential>(<pattern>)
        length(expr.args) == 2 ||
            throw(ArgumentError("Expected one pattern in $expr"))
        existential = existential_symbols[expr.args[1]]
        pattern = parse_pattern(expr.args[2])
    elseif isa(expr, Expr) && expr.head === :(=)
        # <variable> = <pattern>
        variable = expr.args[1]
        isvariable(variable) ||
            throw(ArgumentError("Expected a variable such as _x, given $variable"))
        pattern = parse_pattern(expr.args[2])
    else
        # <pattern>
        pattern = parse_pattern(expr)
    end

    # Separate the match pattern from the constraints
    match_variables = isnothing(variable) ? Symbol[] : Symbol[variable]
    match_arguments = Any[]
    constraints = Expr[]
    for arg in pattern.arguments
        match_argument, constraint = parse_argument(arg)
        push!(match_arguments, match_argument)
        isvariable(match_argument) && union!(match_variables, [match_argument])
        isnothing(constraint) || push!(constraints, constraint)
    end
    names = pattern.arguments isa NamedTuple ? keys(pattern.arguments) : nothing
    match_pattern = Pattern(pattern.predicate, make_arguments(names, match_arguments))
    if isnothing(names)
        any(isdunderwildcard, match_arguments[1:end-1]) &&
            throw(ArgumentError("__ must be the last argument of a pattern, given $expr"))
    else
        any(isdunderwildcard, match_arguments) &&
            throw(ArgumentError("__ cannot be the value of a field, given $expr"))
        all(isfieldname, names) ||
            throw(ArgumentError("A field name cannot be a wildcard or variable, " *
                                "given $expr"))
    end
    ispattern(match_pattern) || throw(ArgumentError("Malformed pattern $expr"))

    # The variables of an existential pattern are only visible to its own constraints
    isnothing(existential) && union!(action_variables, match_variables)
    join_variables = union(action_variables, match_variables)

    # Constraints can only use the variables of this clause and earlier ones
    for constraint in constraints
        unbound = setdiff(constraint_variables(constraint), join_variables)
        isempty(unbound) ||
            throw(ArgumentError("Constraint $constraint uses $(join(unbound, ", ")), " *
                                "which is not bound by this or an earlier clause"))
    end

    # Check constraints in the match node unless they use variables from other clauses
    is_join(constraint) =
        classify_constraint(constraint, match_variables) === GLOBAL_VARIABLES
    match_constraints = filter(!is_join, constraints)
    join_constraints = filter(is_join, constraints)
    return Clause(goal,
                  variable,
                  existential,
                  pattern,
                  match_pattern,
                  match_variables,
                  match_constraints,
                  Expr[constraint_function(c) for c in match_constraints],
                  join_variables,
                  join_constraints,
                  Expr[constraint_function(c) for c in join_constraints],
                  action_variables)
end

"""
    constraint_function(constraint)

Return the expression of a function that checks `constraint`. It takes the bindings of a
match, and binds the variables the constraint uses to their values before evaluating it,
as in `bindings -> let _x = bindings[:_x]; _x > 3 end`. Its argument has a generated name,
so that it cannot hide a name the constraint uses.
"""
function constraint_function(constraint)
    bindings = gensym(:bindings)
    lookups = [:($v = $bindings[$(QuoteNode(v))]) for v in constraint_variables(constraint)]
    return Expr(:->, bindings, Expr(:let, Expr(:block, lookups...), constraint))
end

"""
    @rule (<rule name>, <ruleset> [, <symbol> = <value>...]) begin
        <precondition>...
      =>
        <action>...
    end

    @rule (<rule name>, <ruleset> [, <symbol> = <value>...]) begin
        <goal>
      <=
        <precondition>...
    [ =>
        <action>... ]
    end

Define a rule. If the ruleset already has a rule with this name, the new definition
replaces it and keeps its position.

The second form defines a backward rule, which proves its goal when it is wanted, by a
query with [`@check`](@ref) or by another rule's precondition. When its preconditions
hold, it asserts the goal with their bindings filled in, and then runs its action, if it
has one. The goal is a plain pattern: it can't be existential, bind a variable to its
fact, or have constraints.

# Arguments
- <rule name>: the name of the rule (not evaluated)
- <ruleset>: the ruleset to which to add the rule (evaluated)
- <symbol> = <value>: a pragma, such as `priority = 10` (the value is evaluated)
- <goal>: for a backward rule, the pattern it proves
- <precondition>...: the precondition patterns for the rule
- <action>...: the actions for the rule

# Clauses
- pragma(<symbol> = <value>)
- <existential>(<pattern>), where the existential is `no` (or `notany`), `any`, `all`, or
  `notall`
- <variable> = <pattern>
- <pattern>

# Pattern arguments
- constant - a number, string, symbol, `Bool`, or `nothing`, which matches itself
- wildcard - matches anything without binding
- variable - matches anything with binding
- variable:<boolean expression> - matches anything with binding if the
  <boolean expression> is true
- comparison - short for variable:<comparison>, such as `_x > 3` or `1 < _x < 5`

Boolean expressions and actions are evaluated where the rule is defined.
"""
macro rule(spec, body)
    # Spec is (<rule name>, <ruleset> [, <symbol> = <value> ...])
    isa(spec, Expr) && spec.head === :tuple && length(spec.args) >= 2 ||
        throw(ArgumentError("Rule spec must be (<rule name>, <ruleset>), given $spec"))
    isa(spec.args[1], Symbol) ||
        throw(ArgumentError("Rule name must be a symbol, given $(spec.args[1])"))
    rule_name = QuoteNode(spec.args[1]) # quote the rule name
    ruleset = spec.args[2] # we will evaluate the ruleset
    pragmas = Pair{Symbol, Any}[parse_pragma(pragma) for pragma in spec.args[3:end]]

    # Find delimiting arrows
    ndx_1 = findfirst(clause -> clause === :(<=), body.args)
    ndx_2 = findfirst(clause -> clause === :(=>), body.args)
    if isnothing(ndx_1) && isnothing(ndx_2)
        throw(ArgumentError("Neither <= nor => found in clauses"))
    end

    # Process pragmas and preconditions
    clauses = Clause[]
    action_variables = Symbol[]
    end_1 = isnothing(ndx_2) ? length(body.args) : ndx_2 - 1
    for (ndx, clause) in enumerate(body.args[1:end_1])
        (isa(clause, LineNumberNode) || clause === :(<=)) && continue
        if isa(clause, Expr) && clause.head === :call && clause.args[1] === :pragma
            append!(pragmas, map(parse_pragma, clause.args[2:end]))
        else
            goal = !isnothing(ndx_1) && ndx < ndx_1
            push!(clauses, parse_clause(clause, goal, action_variables))
        end
    end

    # A backward rule has exactly one goal, before <=, and it is a plain pattern
    if !isnothing(ndx_1)
        goals = filter(clause -> clause.goal, clauses)
        length(goals) == 1 ||
            throw(ArgumentError("A backward rule must have exactly one goal before <=, " *
                                "given $(length(goals))"))
        goal = only(goals)
        isnothing(goal.existential) && isnothing(goal.variable) &&
            isempty(goal.match_constraints) && isempty(goal.join_constraints) ||
            throw(ArgumentError("A goal cannot be existential, bind a variable to its " *
                                "fact, or have constraints: $(goal.pattern)"))
    end

    # Build the action function
    action = isnothing(ndx_2) ? nothing :
             Expr(:->, Expr(:tuple, action_variables...),
                  Expr(:block, body.args[ndx_2 + 1:end]...))

    # Return code to add the rule to the ruleset. The caller's code is escaped so that it is
    # evaluated where the rule is defined.
    pragma_pairs = [:($(QuoteNode(symbol)) => $(esc(value))) for (symbol, value) in pragmas]
    preconditions = [:(Precondition($clause,
                                    Function[$(map(esc, clause.match_functions)...)],
                                    Function[$(map(esc, clause.join_functions)...)]))
                     for clause in clauses]
    quote
        addRule!($rule_name,
                 $(esc(ruleset)),
                 IdDict{Symbol, Any}(Pair{Symbol, Any}[$(pragma_pairs...)]),
                 Precondition[$(preconditions...)],
                 $(esc(action)))
    end
end

"Add a list of facts to the initial facts for a ruleset."
function addFacts!(ruleset::Ruleset,
                   name::Symbol,
                   facts::Vector{Fact})
    append!(ruleset.facts, facts)
end

"""
    @facts (<name>, <ruleset>) begin
        <fact>...
    end

Specify a list of initial facts that are asserted when the ruleset is activated.

# Arguments
- <name>: the name of the set of facts, which is currently unused
  (not evaluated)
- <ruleset>: the ruleset to which to add the facts (evaluated)
- <fact>...: the initial facts (not evaluated), each with either positional arguments,
  such as `parent(bob, al)`, or fields, such as `person(name=bob, age=42)`

# Notes
- A wildcard (_) or `nothing` in a fact is replaced with nothing and is used to
  signify that a field in a fact has no value
"""
macro facts(spec, body)
    # Spec is (<name>, <ruleset>)
    name = QuoteNode(spec.args[1]) # quote the name
    ruleset = spec.args[2] # we'll evaluate the ruleset
    facts = Fact[]
    for clause in body.args
        # Ignore LineNumberNode instances in clauses
        isa(clause, LineNumberNode) && continue
        pattern = parse_pattern(clause)
        # map keeps the field names of a named tuple
        fact = Fact(pattern.predicate,
                    map(arg -> iswildcard(arg) ? nothing : arg, pattern.arguments))
        isfact(fact) || throw(ArgumentError("Malformed fact $clause"))
        push!(facts, fact)
    end
    # Generate addFacts! call
    quote
        addFacts!($(esc(ruleset)),
                  $name,
                  $facts)
    end
end

"""
    addTemplate!(ruleset::Ruleset, template::Template)

Add `template` to the ruleset, replacing any template it has for the same predicate.
"""
function addTemplate!(ruleset::Ruleset, template::Template)
    ruleset.templates[template.predicate] = template
    return nothing
end

"""
    @template <ruleset> <predicate>(<field>, <field>=<default>...)

Declare the fields of the facts with a predicate, as in
`@template rules person(name, age, city=nothing)`. A field with a default can be left out
of a fact, and is given the default. The ruleset is evaluated, but the fields and defaults
are not: defaults are constants written as in [`@facts`](@ref), where `_` or `nothing`
stands for `nothing`.

When the ruleset is activated, its template applies to every fact with the predicate that
is asserted from then on, including the ruleset's initial facts. Such a fact must have
fields, all of which are in the template, and a value for each field without a default.
`activate` throws an `ArgumentError` before it changes anything if:

- a rule of the ruleset, or a rule already active, has a pattern with the predicate that
  has positional arguments, or a field the template does not have;
- an initial fact of the ruleset, or a fact already in working memory, with the predicate
  does not fit the template, as an asserted fact must;
- another ruleset already activated has a different template for the predicate.

A second `@template` for the same predicate in a ruleset replaces the first.
"""
macro template(ruleset, clause)
    isa(clause, Expr) && clause.head === :call && isa(clause.args[1], Symbol) &&
        Base.isidentifier(clause.args[1]) && isfieldname(clause.args[1]) ||
        throw(ArgumentError("Expected a template such as person(name, age=0), " *
                            "given $clause"))
    predicate = clause.args[1]
    args = clause.args[2:end]
    # Fields after a semicolon are in a :parameters expression, which comes first
    if !isempty(args) && Meta.isexpr(args[1], :parameters)
        args = vcat(args[2:end], args[1].args)
    end
    isempty(args) && throw(ArgumentError("A template must have fields, given $clause"))
    fields = Symbol[]
    default_names = Symbol[]
    default_values = Any[]
    for arg in args
        if isa(arg, Symbol)
            push!(fields, arg)
        elseif Meta.isexpr(arg, (:kw, :(=))) && isa(arg.args[1], Symbol)
            value = arg.args[2]
            push!(fields, arg.args[1])
            push!(default_names, arg.args[1])
            push!(default_values, iswildcard(value) || value === :nothing ? nothing : value)
        else
            throw(ArgumentError("Expected a field such as age or age=0, given $arg " *
                                "in $clause"))
        end
    end
    all(isfieldname, fields) ||
        throw(ArgumentError("A field name cannot be a wildcard or variable, given $clause"))
    allunique(fields) ||
        throw(ArgumentError("Each field can only be given once, given $clause"))
    defaults = NamedTuple{Tuple(default_names)}(Tuple(default_values))
    isempty(defaults) || isfact(Fact(predicate, defaults)) ||
        throw(ArgumentError("A default must be a constant, given $clause"))
    template = Template(predicate, fields, defaults)
    quote
        addTemplate!($(esc(ruleset)), $template)
    end
end
