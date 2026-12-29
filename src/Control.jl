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

# ------------------------------------------------------------------------------
#
# Assert, Retract, and Replace
#
# ------------------------------------------------------------------------------

# ------------------------------------------------------------------------------
# Constraint errors
# ------------------------------------------------------------------------------

"""
    ConstraintError <: Exception

An error thrown by a rule's constraint while the engine was matching facts.

The engine takes the constraint to be false, so that the rule network stays consistent,
and finishes what it was doing. It then throws a `ConstraintError`. If it was asserting a
fact, it first undoes the assertion, so working memory and the agenda are as they were.

# Fields
- `context::String`: what the engine was doing
- `exception`: the exception that the constraint threw
- `backtrace`: where the constraint threw it
"""
struct ConstraintError <: Exception
    context::String
    exception::Any
    backtrace::Any
end

function Base.showerror(io::IO, e::ConstraintError)
    println(io, "ConstraintError: a constraint threw an error ", e.context, ":")
    showerror(io, e.exception, e.backtrace)
end

"""
    check_constraint(func::Function, args...)::Bool

Call the constraint function `func` and return its result, which must be a `Bool`. If it
throws an error, return `false`, and record the error in the current inference unless one
is already recorded. See [`ConstraintError`](@ref).
"""
function check_constraint(func::Function, args...)::Bool
    try
        result = func(args...)
        result isa Bool || throw(TypeError(:constraint, "", Bool, result))
        return result
    catch e
        inference = active_inference()
        if isnothing(inference.constraint_error)
            inference.constraint_error = (e, catch_backtrace())
        end
        return false
    end
end

"""
    throw_constraint_error(context::String)

Throw a [`ConstraintError`](@ref) for the error recorded in the current inference, if
there is one, and clear it. `context` says what the engine was doing.
"""
function throw_constraint_error(context::String)
    inference = active_inference()
    error = inference.constraint_error
    isnothing(error) && return nothing
    inference.constraint_error = nothing
    throw(ConstraintError(context, error...))
end

# ------------------------------------------------------------------------------
# Assert
#
# @posit(clause)
#   |
#   v
# assert(predicate::Symbol, arguments...)::Assertion
#   |
#   v
# assert(fact::Fact)::Assertion
#   |
#   v
# assert(assertion::Assertion)::Assertion
# ------------------------------------------------------------------------------

"""
    assert(assertion::Assertion)::Assertion

Add the assertion to the assertion indexes and match against match nodes.

At this point, we know that assertion is a new assertion in the current
inference - because assert(::Fact) would have returned the existing assertion.

1. Trace ">>> f-<sequence>: <fact>"
2. Add assertion to assertion indexes
3. Propagate match to the match nodes for the predicate and its superclasses, logging the
   agenda changes
4. If a constraint threw an error:
   - Remove the assertion
   - Undo the logged agenda changes, which include those made by removing it
   - Throw a ConstraintError

Removing the assertion leaves the rule network as it was, but not necessarily the agenda:
a rule instance that was removed and added again would move, and one whose rule has
already run, and whose match the assertion withdrew, would be added again. Undoing the
logged changes puts the agenda back as it was.
"""
function assert(assertion::Assertion)::Assertion
    # Trace assertion
    @inference_trace(">>> f-$(assertion.seq): $(assertion.fact)")
    # Add assertion to assertion indexes
    inference = active_inference()
    inference.working_memory[assertion.seq] = assertion
    inference.assertion_index[assertion.fact] = assertion
    # Propagate match to the match nodes for the predicate and its superclasses, logging the
    # agenda changes. The log's vector is reused from one assertion to the next
    log = empty!(inference.agenda_log_buffer)
    next_instance_seq = inference.next_instance_seq
    n_pending = length(inference.pending_goals)
    inference.agenda_log = log
    try
        for predicate in predicate_ancestors(inference, assertion.fact.predicate),
            match_node in get(inference.match_index, predicate, ())
            match_assertion(match_node, assertion)
        end
        # If a constraint threw an error, undo the assertion and throw it
        if !isnothing(inference.constraint_error)
            remove_assertion(assertion)
            inference.agenda_log = nothing
            undo_agenda_changes!(inference, log)
            inference.next_instance_seq = next_instance_seq
            # Drop the goals the assertion posted
            resize!(inference.pending_goals, n_pending)
            throw_constraint_error("while asserting $(assertion.fact), so it was not " *
                                   "asserted")
        end
        # Send the goals the assertion posted
        send_goals!(inference)
        # The message is made only if there is an error, as formatting the fact is costly
        isnothing(inference.constraint_error) ||
            throw_constraint_error("while posting goals for $(assertion.fact)")
    finally
        inference.agenda_log = nothing
    end
    return assertion
end

"""
    assert(fact::Fact)::Assertion

Assert a `fact` into the current working memory. If the `fact` has already been
asserted, then just return the existing assertion. Otherwise, create a new
assertion, add it to the working memory (i.e., update the indexes in the current
inference), and propagate it to the rule network.

1. Apply the template for the fact's predicate, if there is one
2. If fact is already asserted:
   - Trace "=== f-<sequence>: <fact>"
   - Return the existing assertion
3. Create a new assertion
4. Add assertion to indexes and propagate

Usually, you will use the @posit macro, which is more convenient.
"""
function assert(fact::Fact)::Assertion
    # Apply the template for the fact's predicate
    fact = templated(fact)
    # If fact is already asserted, return the existing assertion
    existing = get(active_inference().assertion_index, fact, nothing)
    if !isnothing(existing)
        @inference_trace("=== f-$(existing.seq): $fact")
        return existing
    end
    # Create a new assertion
    seq = inference_next_seq!()
    assertion = Assertion(seq, fact)
    # Add assertion to indexes and propagate
    return assert(assertion)
end

"""
    assert(predicate::Symbol, arguments...)::Assertion
    assert(predicate::Symbol; fields...)::Assertion

Assert the fact given by its predicate and either its positional arguments or its fields,
as in `assert(:person; name=:bob, age=42)`, but not both. This is used by the @posit macro
for convenience.
"""
assert(predicate::Symbol, arguments...; fields...)::Assertion =
    assert(make_fact(predicate, arguments...; fields...))

"""
    make_fact(predicate::Symbol, arguments...; fields...)::Fact

Return the fact with `predicate` and either its positional arguments or its fields, but not
both.
"""
function make_fact(predicate::Symbol, arguments...; fields...)::Fact
    isempty(fields) && return Fact(predicate, arguments)
    isempty(arguments) ||
        throw(ArgumentError("A fact cannot have both positional arguments and fields"))
    return Fact(predicate, values(fields))
end

"""
    templated(fact::Fact)::Fact

Return `fact` with the template for its predicate applied, if the current inference has
one; see [`apply_template`](@ref Retiform.apply_template).
"""
function templated(fact::Fact)::Fact
    templates = active_inference().templates
    isempty(templates) && return fact
    template = get(templates, fact.predicate, nothing)
    return isnothing(template) ? fact : apply_template(template, fact)
end

"""
    checked_fact(fact::Fact)::Fact

Return `fact` with its template applied, as asserting it would, or throw an
`ArgumentError` if it is not well formed or does not fit its template. This checks a fact
before an assertion is retracted to replace it, so that the assertion is kept if the new
fact can't be asserted.
"""
function checked_fact(fact::Fact)::Fact
    fact = templated(fact)
    isfact(fact) || throw(ArgumentError("not a well-formed fact: $fact"))
    return fact
end

"""
    @posit(clause)

Assert a fact in the current working memory and return its assertion. Symbols are
not evaluated unless they are variables or interpolated with a dollar sign, as in
`\$(expr)`.

The clause has either positional arguments, as in `@posit parent(bob, al)`, or fields, as
in `@posit person(name=bob, age=\$(n + 1))`, but not both.

# Clause arguments and field values
- wildcard or `nothing`: insert nothing
- variable: use its (escaped) value
- symbol: quote it
- `\$(expr)`: interpolation, which inserts the value of `expr`
- otherwise use its escaped value

# Notes
- We would rather name this @assert but that conflicts with the @assert macro
  from Base.
"""
macro posit(clause)
    quote
        assert($(posit_arguments(clause)...))
    end
end

"""
    @check(pattern)

Prove `pattern` with the backward rules of the current inference, and return the bindings
of each distinct answer, as for [`check`](@ref). The pattern is a constant, as in a rule:
symbols are not evaluated, and `_x` is a pattern variable. Its arguments or fields can't
have constraints, and it can't be existential or bind a variable to its fact.

```julia
@check bad_mood(alison)  # [Bindings()] if alison is in a bad mood, and [] otherwise
@check bad_mood(_who)    # the bindings of _who for each person in a bad mood
```
"""
macro check(expr)
    clause = parse_clause(expr, false, Symbol[])
    isnothing(clause.existential) && isnothing(clause.variable) &&
        isempty(clause.match_constraints) && isempty(clause.join_constraints) ||
        throw(ArgumentError("@check needs a pattern without constraints, an existential, " *
                            "or a fact variable, given $expr"))
    return :(check($(clause.match_pattern)))
end

"""
    check(pattern::Pattern, inference::Inference=active_inference())::Vector{Bindings}

Prove `pattern` and return the bindings of each distinct answer, in the order in which the
facts that give them were asserted: `[null_bindings]` if a pattern without variables is
true, and an empty vector if nothing matches. The answers include the facts of the
subclasses of the pattern's predicate, and the goal is proved by their backward rules too;
see [`@class`](@ref).

1. Start the inference, if it hasn't started, as [`start_inference`](@ref) does
2. Post the pattern as a goal, unless it is already posted (goals last for the rest of the
   inference)
3. Run backward rule instances until there are none. Forward rule instances wait for
   the next [`start_inference`](@ref)
4. Return the distinct bindings of the pattern over working memory, as every fact proved
   is asserted

Throw an `ArgumentError` if called from a rule action, or if the pattern doesn't fit the
template of its predicate. If a backward rule's action stops the inference, with
[`succeed`](@ref), [`fail`](@ref), or [`stop_simulation`](@ref), the query stops running
rules and returns the answers so far.
"""
function check(pattern::Pattern, inference::Inference=active_inference())::Vector{Bindings}
    inference.running && throw(ArgumentError("@check can't be used inside a rule action"))
    template = get(inference.templates, pattern.predicate, nothing)
    isnothing(template) || check_pattern(template, pattern)
    @inference inference begin
        begin_inference!(inference)
        post_goal!(pattern)
        send_goals!(inference)
        throw_constraint_error("while posting the goal $pattern")
        inference.running = true
        try
            while true
                rule_instance = next_instance(inference; backward_only=true)
                isnothing(rule_instance) && break
                run_instance!(inference, rule_instance)
            end
        catch e
            isa(e, StopSimulation) || rethrow()
            @inference_trace("--- End Inference (status = $(e.status)) ---")
        finally
            inference.running = false
        end
        answers = Bindings[]
        for assertion in values(inference.working_memory)
            bindings = unify(pattern, assertion.fact)
            isnothing(bindings) || bindings in answers || push!(answers, bindings)
        end
        return answers
    end
end

"""
    posit_arguments(clause)

Return the quoted predicate and the argument expressions of a fact clause for `assert`, as
described for [`@posit`](@ref).
"""
function posit_arguments(clause)
    isa(clause, Expr) && clause.head === :call && isa(clause.args[1], Symbol) ||
        throw(ArgumentError("Expected a fact such as p(1), given $clause"))
    names, values = split_fields(clause)
    args = Any[posit_value(value) for value in values]
    # Fields become keyword arguments of assert
    isnothing(names) || (args = Any[Expr(:kw, name, arg) for (name, arg) in zip(names, args)])
    return Any[QuoteNode(clause.args[1]), args...]
end

"Return the expression for one argument or field value of a fact clause in @posit."
function posit_value(arg)
    if isa(arg, Symbol) # Symbols - including wildcards and variables
        if iswildcard(arg) || arg === :nothing # wildcard or nothing - insert nothing
            return nothing
        elseif isvariable(arg) # variable - use its (escaped) value
            return esc(arg)
        else # otherwise quote it
            return QuoteNode(arg)
        end
    elseif isa(arg, Expr) && arg.head == :$ # interpolation
        return esc(arg.args[1])
    else
        return esc(arg)
    end
end

# ------------------------------------------------------------------------------
# Retract
#
# retract(assertion::Assertion)::Nothing
# ------------------------------------------------------------------------------

"""
    retract(assertion::Assertion)::Nothing

Remove the assertion from working memory and propagate the unmatch.

1. If assertion isn't the one in the index for its fact, warn and return nothing
2. Trace "<<< f-<sequence>: <fact>"
3. Remove assertion from the indexes
4. Propagate unmatch to the match nodes for its predicate and its superclasses
5. Send the goals that the retraction posted; see [`send_goals!`](@ref Retiform.send_goals!)
6. Throw a [`ConstraintError`](@ref) if a constraint threw an error
7. Return nothing
"""
function retract(assertion::Assertion)::Nothing
    inference = active_inference()
    # Do nothing if this assertion isn't in working memory. An assertion of the same fact
    # with another sequence number is a stale one, which has already been retracted.
    # To do: Is this the right thing to do?
    if get(inference.assertion_index, assertion.fact, nothing) !== assertion
        @warn "retract: Assertion not found in current environment" assertion
        return nothing
    end
    remove_assertion(assertion)
    send_goals!(inference)
    isnothing(inference.constraint_error) ||
        throw_constraint_error("while retracting $(assertion.fact)")
    return nothing
end

"""
    remove_assertion(assertion::Assertion)

Remove the assertion from working memory and propagate the unmatch, without checking that
it is in working memory or for constraint errors.
"""
function remove_assertion(assertion::Assertion)
    inference = active_inference()
    # Trace retraction
    @inference_trace("<<< f-$(assertion.seq): $(assertion.fact)")
    # Remove assertion from the indexes
    delete!(inference.working_memory, assertion.seq)
    delete!(inference.assertion_index, assertion.fact)
    # Propagate unmatch to the match nodes for its predicate and its superclasses
    for predicate in predicate_ancestors(inference, assertion.fact.predicate),
        match_node in get(inference.match_index, predicate, ())
        unmatch(match_node, assertion)
    end
    return nothing
end

# ------------------------------------------------------------------------------
# Replace
#
# @replace assertion clause
# ------------------------------------------------------------------------------

"""
    @replace assertion clause

Replace the assertion with the fact clause, and return the new assertion. First, remove
the assertion, then assert the fact clause as [`@posit`](@ref) does. This does not reuse
the assertion, which is immutable.

The new fact is checked first: if it is not well formed, or does not fit the template for
its predicate, this throws an `ArgumentError` and the assertion is kept.
"""
macro replace(assertion, clause)
    quote
        let fact = checked_fact(make_fact($(posit_arguments(clause)...)))
            retract($(esc(assertion)))
            assert(fact)
        end
    end
end

"""
    @modify assertion name=value...

Replace the assertion, whose fact must have fields, with a copy of its fact in which the
given fields have the given values, and return the new assertion. A field the fact does not
have is added. The values are written as for [`@posit`](@ref), so `_` or `nothing` sets a
field to `nothing`, and `\$(expr)` inserts the value of `expr`.

The fields can be separated by spaces or commas, as in `@modify _p age=43 city="York"` or
`@modify(_p, age=\$(_a + 1))`.

Like [`@replace`](@ref), this retracts the assertion and asserts a new fact, so rules that
match the new fact can run again. If the new fact is already asserted, the existing
assertion is returned.
"""
macro modify(assertion, fields...)
    # @modify(_p; age=1) puts the fields first, as keyword arguments
    if !isempty(fields) || Meta.isexpr(assertion, :parameters)
        args = Any[assertion, fields...]
        i = findfirst(arg -> Meta.isexpr(arg, :parameters), args)
        if !isnothing(i)
            parameters = popat!(args, i)
            append!(args, parameters.args)
        end
        assertion, fields = args[1], args[2:end]
    end
    isempty(fields) &&
        throw(ArgumentError("Expected fields to modify, such as @modify _p age=43"))
    for field in fields
        Meta.isexpr(field, (:(=), :kw)) && isa(field.args[1], Symbol) ||
            throw(ArgumentError("Expected a field such as age=43, given $field"))
    end
    names = Symbol[field.args[1] for field in fields]
    allunique(names) ||
        throw(ArgumentError("Each field can only be given once, given $(join(fields, ' '))"))
    kws = Any[Expr(:kw, field.args[1], posit_value(field.args[2])) for field in fields]
    return :(modify($(esc(assertion)); $(kws...)))
end

"""
    modify(assertion::Assertion; fields...)::Assertion

Retract `assertion` and assert a copy of its fact with `fields` changed or added, as
[`@modify`](@ref) does. Throws an `ArgumentError`, and leaves the assertion in working
memory, if its fact has positional arguments, or the new fact is not well formed or does not
fit its template.
"""
function modify(assertion::Assertion; fields...)::Assertion
    fact = assertion.fact
    fact.arguments isa NamedTuple ||
        throw(ArgumentError("Only a fact with fields can be modified, given $fact"))
    new_fact = checked_fact(Fact(fact.predicate, merge(fact.arguments, values(fields))))
    retract(assertion)
    return assert(new_fact)
end

# ------------------------------------------------------------------------------
#
# Rule Network
#
# ------------------------------------------------------------------------------

"""
    get_match_node(precondition::Precondition, reuse_nodes::Bool)::Tuple{MatchNode, Bool}

Return the match node for the precondition. If an existing match node matches
the precondition, return it. Otherwise, return a new match node. Returns a Tuple
with the match node and a Boolean indicating whether it is an existing node.

A match node is only reused if its constraint functions are the same objects, compared with
`===`. A constraint written the same way in two places may not be the same: each `@rule`
makes its own functions, and they may use local variables with different values.

1. Look for an existing match node. If found:
   - Return the existing match node (Bool == true)
2. Create a new match node
3. Add new match node to the match node index
4. Return the new match node (Bool == false)
"""
function get_match_node(precondition::Precondition, reuse_nodes::Bool)::Tuple{MatchNode, Bool}
    # Return an existing match node, if found
    inference = active_inference()
    # A goal match node is indexed apart from the match nodes that facts reach
    index = precondition.goal ? inference.goal_index : inference.match_index
    nodes = get!(Vector{MatchNode}, index, precondition.match_pattern.predicate)
    if reuse_nodes
        for node in nodes
            if node.precondition.clause.goal === precondition.clause.goal &&
               node.precondition.clause.variable === precondition.clause.variable &&
               node.precondition.clause.pattern == precondition.clause.pattern &&
               length(node.match_functions) == length(precondition.match_functions) &&
               all(node.match_functions .=== precondition.match_functions)
                return (node, true)
            end
        end
    end
    # Create a new match node
    id = "M$(inference.next_match_node_seq)"
    inference.next_match_node_seq += 1
    node = MatchNode(id,
                     AbstractNode[],
                     OrderedSet{Match}(),
                     precondition,
                     precondition.match_functions,
                     Ref(0))
    # Add new match node to the match node index
    push!(nodes, node)
    # Return the new match node (Bool == false)
    return (node, false)
end

"""
    get_join_node(left::JoinNode,
                  right::MatchNode,
                  precondition::Precondition,
                  reuse_nodes::Bool)::Tuple{JoinNode, Bool}

Return the join node for the given context. If an existing join node matches
the context, return it. Otherwise, return a new join node. Returns a Tuple
with the join node and a Boolean indicating whether it is an existing node.

A join node with constraints is never reused, as its constraint functions belong to one
rule. The join node's functions take the joined bindings, from which they look up the
variables they use.

1. Look for an existing join node. If found:
   - Return the existing join node (Bool == true)
2. Create a new join node
3. Return the new join node (Bool == false)
"""
function get_join_node(left::JoinNode,
                       right::MatchNode,
                       precondition::Precondition,
                       reuse_nodes::Bool)::Tuple{JoinNode, Bool}
    existential = precondition.existential
    # Return an existing join node, if found
    if reuse_nodes && isempty(precondition.join_functions)
        for node in left.successors
            if !isa(node, JoinNode)
                continue
            end
            if isnothing(existential)
                # Check binding join context
                if isa(node, BindingJoinNode) &&
                   left === node.left &&
                   right === node.right &&
                   isempty(node.join_functions)
                    return (node, true)
                end
            else
                # Check existential join context
                if isa(node, ExistentialJoinNode) &&
                   existential === node.existential &&
                   left === node.left &&
                   right === node.right &&
                   isempty(node.join_functions)
                    return (node, true)
                end
            end
        end
    end
    # Join functions take the joined bindings
    join_functions = precondition.join_functions
    # Create a new join node
    inference = active_inference()
    id = "J$(inference.next_join_node_seq)"
    inference.next_join_node_seq += 1
    if isnothing(existential)
        # Create a new binding join node
        node = BindingJoinNode(id,
                               AbstractNode[],
                               OrderedSet{Match}(),
                               left,
                               right,
                               join_functions,
                               Dict{AbstractNode, Int64}())
    else
        # Create a new existential join node
        node = ExistentialJoinNode(id,
                                   AbstractNode[],
                                   OrderedSet{Match}(),
                                   left,
                                   right,
                                   join_functions,
                                   Dict{AbstractNode, Int64}(),
                                   existential,
                                   Counts())
    end
    # Return the new join node (Bool == false)
    return (node, false)
end

# ------------------------------------------------------------------------------
#
# Ruleset Activation
#
# ------------------------------------------------------------------------------

"""
    activate(ruleset::Ruleset)::Nothing

Activate a ruleset in the current environment. Its rules match the facts already in
working memory as well as those asserted later, and a ruleset can be activated before or
after the inference has started.

A backward rule's goal gets a goal match node, which the goals posted reach, rather than
facts.

If a constraint throws an error while a rule is matched against working memory, the
constraint is taken to be false. The rest of the ruleset is still activated, and then a
[`ConstraintError`](@ref) is thrown.

A rule that is already active in the inference is not activated again, so a ruleset can
be activated again after rules are added to it. Its initial facts are asserted each time;
those already in working memory are unchanged.

The ruleset's templates apply to the facts asserted from then on. Throw an
`ArgumentError`, and change nothing, if they do not fit the rules, the initial facts, or
working memory, or differ from those of a ruleset already activated; see
[`check_templates`](@ref Retiform.check_templates).

The ruleset's classes are added to those of the inference, and the facts in working memory
and the goals posted are matched against the rules of the classes they join; see
[`@class`](@ref). Throw an `ArgumentError`, and change nothing, if a class would be its own
superclass.

1. Check the ruleset templates and classes, and add them to the inference
2. Match working memory and the goals against the rules of the classes they join
3. Activate the ruleset rules that aren't active yet, keeping the first constraint error
4. Assert the ruleset initial facts
5. Throw the constraint error, if there was one
6. Return nothing
"""
function activate(ruleset::Ruleset; reuse_nodes::Bool=true)::Nothing
    inference = active_inference()
    # Check the ruleset templates and classes, and add them to the inference
    check_templates(ruleset, inference)
    gained = merge_classes!(inference, ruleset)
    merge!(inference.templates, ruleset.templates)
    # Match working memory and the goals against the rules of the classes they join
    error = nothing
    if !isnothing(gained)
        match_new_classes!(inference, gained...)
        if !isnothing(inference.constraint_error)
            error = ConstraintError("while matching the classes of the ruleset",
                                    inference.constraint_error...)
        end
        inference.constraint_error = nothing
    end
    # Activate the ruleset rules that aren't active yet, keeping the first constraint error
    active = Base.IdSet{Rule}(rule_node.rule for rule_node in inference.rule_nodes)
    for rule in ruleset.rules
        rule in active && continue
        activate_rule(rule, inference.initial_join, reuse_nodes)
        # Left matches already waiting for what a backward rule can prove ask for it
        rule.direction === :backward &&
            request_goals!(rule.preconditions[1].match_pattern.predicate)
        if isnothing(error) && !isnothing(inference.constraint_error)
            error = ConstraintError("while activating rule $(rule.name)",
                                    inference.constraint_error...)
        end
        inference.constraint_error = nothing
    end
    # Send the goals the rules posted
    send_goals!(inference)
    if isnothing(error) && !isnothing(inference.constraint_error)
        error = ConstraintError("while posting goals", inference.constraint_error...)
    end
    inference.constraint_error = nothing
    # Assert the ruleset initial facts
    for fact in ruleset.facts
        assert(fact)
    end
    # Throw the constraint error, if there was one
    isnothing(error) || throw(error)
    return nothing
end

"""
    check_templates(ruleset::Ruleset, inference::Inference)::Nothing

Throw an `ArgumentError` if the templates of `ruleset`, together with those already in
`inference`, do not fit what activating it would bring together:

1. A template of the ruleset differs from the inference's template for its predicate
2. A pattern of a rule of the ruleset, or of a rule already active, does not fit its
   template; see [`check_pattern`](@ref Retiform.check_pattern)
3. A fact in working memory does not fit a template that is new to the inference: it must
   already have every field, as defaults can't be added to it
4. An initial fact of the ruleset does not fit its template
"""
function check_templates(ruleset::Ruleset, inference::Inference)::Nothing
    # The templates of the ruleset must agree with those of the inference
    templates = copy(inference.templates)
    new_templates = Dict{Symbol, Template}()
    for (predicate, template) in ruleset.templates
        existing = get(templates, predicate, nothing)
        if isnothing(existing)
            new_templates[predicate] = template
        elseif existing != template
            throw(ArgumentError("The template $template is different from $existing, " *
                                "which is already active"))
        end
        templates[predicate] = template
    end
    isempty(templates) && return nothing
    # Patterns of the ruleset's rules and of the active rules
    rules = Iterators.flatten((ruleset.rules, (node.rule for node in inference.rule_nodes)))
    for rule in rules, precondition in rule.preconditions
        pattern = precondition.match_pattern
        template = get(templates, pattern.predicate, nothing)
        isnothing(template) && continue
        try
            check_pattern(template, pattern)
        catch e
            e isa ArgumentError || rethrow()
            throw(ArgumentError("In rule $(rule.name): $(e.msg)"))
        end
    end
    # Facts in working memory, for the templates that are new
    if !isempty(new_templates)
        for assertion in values(inference.working_memory)
            template = get(new_templates, assertion.fact.predicate, nothing)
            isnothing(template) && continue
            apply_template(template, assertion.fact) == assertion.fact ||
                throw(ArgumentError("The fact $(assertion.fact), already in working " *
                                    "memory, does not have every field of the template " *
                                    "$template"))
        end
    end
    # Initial facts of the ruleset
    for fact in ruleset.facts
        template = get(templates, fact.predicate, nothing)
        isnothing(template) || apply_template(template, fact)
    end
    return nothing
end

"""
    activate_rule(rule::Rule, initial_join_node::JoinNode)::Nothing

Activate a rule by adding its nodes to the rule network. Also maintains edge
weights (number of paths to a rule node) for labeling the edges on the rule
network.

Each new node is filled with the matches it would have had if it had been in the network
all along, so a rule sees the facts already in working memory, and a rule activated after
the inference has started still gets the empty match of the initial join node.

1. Process precondition clauses
   - Get/create match node, matching a new one against working memory
   - Get/create join node
   - Link the nodes, and join a new join node's inputs
2. Create rule node, link it to previous join node, and add its matches
3. Return nothing
"""
function activate_rule(rule::Rule, initial_join_node::JoinNode, reuse_nodes::Bool)::Nothing
    inference = active_inference()
    # Process precondition clauses
    previous_join_node = initial_join_node
    for precondition in rule.preconditions
        # Get/create match node. A new one has no successors yet, so matching only fills
        # in its matches and count. It is only given the facts with its predicate or one of
        # its subclasses, as asserting does: its count, used by all(...), is of those
        # facts.
        match_node, match_node_found = get_match_node(precondition, reuse_nodes)
        if !match_node_found && precondition.goal
            # A new goal match node is given the goals already posted
            for goal in collect(values(inference.goals))
                match_goal(match_node, goal)
            end
        elseif !match_node_found
            predicate = precondition.match_pattern.predicate
            for assertion in values(inference.working_memory)
                is_subclass(inference, assertion.fact.predicate, predicate) || continue
                match_assertion(match_node, assertion)
            end
        end
        # Get/create join node
        join_node, join_node_found = get_join_node(previous_join_node,
                                                   match_node,
                                                   precondition,
                                                   reuse_nodes)
        # Link the nodes. A new join node is linked to both of its inputs, even if the
        # match node is an existing one, and joins the matches it already has on the left
        # with those on the right.
        if !join_node_found
            link_nodes(previous_join_node, join_node)
            link_nodes(match_node, join_node)
            for left_match in collect(previous_join_node.matches)
                propagate_match(left_match, previous_join_node, join_node)
            end
        end
        previous_join_node.edge_weights[join_node] =
            get(previous_join_node.edge_weights, join_node, 0) + 1
        previous_join_node = join_node
    end
    # Create rule node, link it to previous join node, and add an instance for each match
    # the join node already has
    id = "R$(inference.next_rule_node_seq)"
    inference.next_rule_node_seq += 1
    rule_node = RuleNode(id, previous_join_node, rule)
    link_nodes(previous_join_node, rule_node)
    previous_join_node.edge_weights[rule_node] =
        get(previous_join_node.edge_weights, rule_node, 0) + 1
    push!(inference.rule_nodes, rule_node)
    for match in collect(previous_join_node.matches)
        propagate_match(match, previous_join_node, rule_node)
    end
    return nothing
end

"""
    merge_bindings(bindings_1::Bindings, bindings_2::Bindings)

Merge two sets of bindings. Where both bind a variable, the binding in `bindings_1` is
kept. Neither set of bindings is changed.
"""
function merge_bindings(bindings_1::Bindings, bindings_2::Bindings)
    merged = bindings_1
    for (variable, value) in bindings_2
        haskey(merged, variable) || (merged = extend_unchecked(merged, variable, value))
    end
    return merged
end

# ------------------------------------------------------------------------------
#
# Match Node Processing
#
# Match nodes process assertions (match) and retractions (unmatch). Match 
# propagates matches and nonmatches. Unmatch unpropagates matches and 
# nonmatches.
# ------------------------------------------------------------------------------

"""
    match_goal(match_node::MatchNode, goal::Goal)

Match a posted goal against the goal of a backward rule, in its goal match node, and
propagate the match if they agree. The match binds the rule's goal
variables to the goal's constants; see [`unify_goal`](@ref Retiform.unify_goal).
"""
function match_goal(match_node::MatchNode, goal::Goal)
    bindings = unify_goal(match_node.precondition.match_pattern, goal.pattern)
    isnothing(bindings) && return nothing
    propagate_match_to_successors(Match((), bindings, goal), match_node)
    return nothing
end

"""
    post_goal!(pattern::Pattern)

Post a goal, to be sent through the rule network at the next safe point, by
[`send_goals!`](@ref Retiform.send_goals!). Goals are queued rather than sent at once, so
that a match being propagated never sets off another propagation.
"""
post_goal!(pattern::Pattern) = (push!(active_inference().pending_goals, pattern); nothing)

"""
    request_goal!(left_match::Match, join_node::JoinNode)

Post a goal for the pattern of a join node's match node, with the variables the left match
binds filled in, if a backward rule for its predicate, or for one of its subclasses, could
prove it. This is how forward rules, and the
preconditions of backward rules, start backward chaining.
"""
function request_goal!(left_match::Match, join_node::JoinNode)
    right = join_node.right
    (isnothing(right) || right.precondition.goal) && return nothing
    pattern = right.precondition.match_pattern
    inference = active_inference()
    goal = nothing
    # The backward rules of the predicate's subclasses can prove it too
    for predicate in predicate_descendants(inference, pattern.predicate)
        nodes = get(inference.goal_index, predicate, nothing)
        isnothing(nodes) && continue
        isnothing(goal) && (goal = substitute(pattern, left_match.bindings))
        if any(node -> !isnothing(unify_goal(node.precondition.match_pattern, goal)), nodes)
            post_goal!(goal)
            return nothing
        end
    end
    return nothing
end

"""
    request_goals!(predicate::Symbol)

Request goals for the left matches already waiting at the join nodes whose match nodes have
`predicate` or one of its superclasses, as when a backward rule that can prove it is
activated.
"""
function request_goals!(predicate::Symbol)
    inference = active_inference()
    for superclass in predicate_ancestors(inference, predicate),
        match_node in get(inference.match_index, superclass, ())
        for join_node in match_node.successors
            join_node isa JoinNode && join_node.right === match_node || continue
            for left_match in join_node.left.matches
                request_goal!(left_match, join_node)
            end
        end
    end
    return nothing
end

"""
    send_goals!(inference::Inference)

Send the pending goals through the rule network, at a safe point: after an assertion,
retraction, or activation, or when the inference starts. A goal already posted, up to the
names of its variables, is not sent again. Each goal is given the next goal number, traced
as `+++ g-<number>: <pattern>`, and matched against the goal match nodes for its
predicate and its subclasses, which may post more goals, until none is left.
"""
function send_goals!(inference::Inference)
    pending = inference.pending_goals
    while !isempty(pending)
        goal = popfirst!(pending)
        reprove!(inference, goal)
        key = canonical_goal(goal)
        haskey(inference.goals, key) && continue
        posted = Goal(inference.next_goal_seq, goal)
        inference.next_goal_seq -= 1
        inference.goals[key] = posted
        @inference_trace("+++ $posted: $goal")
        for predicate in predicate_descendants(inference, goal.predicate),
            match_node in collect(get(inference.goal_index, predicate, ()))
            match_goal(match_node, posted)
        end
    end
    return nothing
end

"""
    match_assertion(match_node::MatchNode, assertion::Assertion)

Match the fact in the assertion against the pattern in the match node and
propagate the match or nonmatch through the rule network.

1. Increment match count - used for existential processing
2. Create the initial binding including the assertion variable if there is one
3. Unify the match node pattern with the assertion fact
4. Check match constraints
5. Propagate match or nonmatch to successors
"""
function match_assertion(match_node::MatchNode, assertion::Assertion)
    # Increment match count - used for existential processing
    match_node.n[] += 1
    # Create the initial binding including the assertion variable if there is
    # one. This allows the assertion variable to be used in the match.
    precondition = match_node.precondition
    initial_bindings = null_bindings
    if !isnothing(precondition.variable)
        initial_bindings = extend_unchecked(initial_bindings, precondition.variable,
                                            assertion)
    end
    # Unify the match node pattern with the assertion fact
    bindings = unify(precondition.match_pattern,
                     assertion.fact,
                     initial_bindings,
                     precondition.argument_kinds)
    # Check match constraints, which take the bindings
    if !isnothing(bindings)
        for func in precondition.match_functions
            if !check_constraint(func, bindings)
                bindings = nothing
                break
            end
        end
    end
    # Propagate match or nonmatch to successors
    if !isnothing(bindings)
        # Create and propagate match to successors
        match = Match((assertion,), bindings)
        propagate_match_to_successors(match, match_node)
    else
        # Propagate nonmatch to successors
        propagate_nonmatch_to_successors(match_node)
    end
end

"""
    unmatch(match_node::MatchNode, assertion::Assertion)

Retract (unmatch) an assertion from the match node and unpropagate the match
or nonmatch through the rule network.

1. Decrement match count - used for existential processing
2. Search for assertion in match node matches, if found:
   - Unpropagate match to successors
   - Return nothing
5. Unpropagate nonmatch to successors
"""
function unmatch(match_node::MatchNode, assertion::Assertion)
    # Decrement match node - used for existential processing
    match_node.n[] -= 1
    # Find the assertion's match, of which there is at most one, and remove it if found
    match = get(match_node.by_assertion, assertion.seq, nothing)
    if !isnothing(match)
        unpropagate_match_to_successors(match, match_node)
        return nothing
    end
    # Unpropagate nonmatch to successors
    unpropagate_nonmatch_to_successors(match_node)
end

# ------------------------------------------------------------------------------
#
# Match Propagation and Unpropagation
#
#   - Propagate match
#   - Propagate nonmatch
#   - Unpropagate match
#   - Unpropagate nonmatch
#
# ------------------------------------------------------------------------------

# ------------------------------------------------------------------------------
# Propagate Match
#
#   - Propagate match from match node to binding join node
#   - Propagate match from match node to existential join node
#   - Propagate match from join node to binding join node
#   - Propagate match from join node to existential join node
#   - Propagate match from join node to rule node
# ------------------------------------------------------------------------------

function propagate_match end

"""
    propagate_match_to_successors(match::Match, node::AbstractNode)

Add match to node matches and propagate to the node successors. Do nothing if the node
already has the match.

A match can reach a node twice when a rule uses the same pattern twice, as both of its
preconditions then share one match node. The second arrival is ignored, so the rule
instance is added to the agenda only once.
"""
function propagate_match_to_successors(match::Match, node::AbstractNode)
    # Do nothing if the node already has the match
    match ∈ node.matches && return nothing
    # Add match to node matches
    add_match(match, node)
    # Propagate match to successor nodes
    for successor in node.successors
        # Dispatch to appropriate propagater
        propagate_match(match, node, successor)
    end
    return nothing
end

"""
    propagate_match(right_match::Match, source::MatchNode, target::BindingJoinNode)

Propagate a right match from a match node to a binding join node.

1. Iterate over all join node left matches (from left join node):
   - Join left and right matches
   - Do nothing if no join
   - Propagate joined match to successors
"""
function propagate_match(right_match::Match, source::MatchNode, target::BindingJoinNode)
    # The match node has already added the right match to the target's memory
    memory = target.memory
    # Iterate over the left matches with the same key, which are the only ones that can join
    for left_match in candidates(memory.left, memory, right_match)
        # Join left and right matches
        joined_match = join_matches(left_match, right_match, target)
        if isnothing(joined_match)
            continue
        end
        # Propagate joined match to successors
        propagate_match_to_successors(joined_match, target)
    end
end

"""
    propagate_match(right_match::Match, source::MatchNode, target::ExistentialJoinNode)

Propagate a match from a match node to an existential join node.

1. Get match count from the match node, which went up by 1
2. Iterate over all join node left matches (from left join node):
   - Join left and right matches
   - Update the left match count, which either stays the same or goes up by 1
   - Process the existential

Existential processing in a join node is based on the inferred change in join
count for the joined match as shown in the following table. Note that it is the
left match that is propagated not the joined match.
```
existential | joined match? | count | interpretation
------------+---------------+-------+-------------------------------------------
no          | true          | 1     | count went from 0 to 1
            |               |       | unpropagate left match to successors
------------+---------------+-------+-------------------------------------------
any         | true          | 1     | count went from 0 to 1
            |               |       | propagate left match to successors
------------+---------------+-------+-------------------------------------------
all         | false         | n - 1 | count went from n to n - 1
            |               |       | unpropagate left match to successors
------------+---------------+-------+-------------------------------------------
notall      | false         | n - 1 | count went from n to n - 1
            |               |       | propagate left match to successors
------------+---------------+-------+-------------------------------------------
```
"""
function propagate_match(right_match::Match, source::MatchNode, target::ExistentialJoinNode)
    # The match node has already added the right match to the target's memory
    # Get match count from the match node, which went up by 1
    n = target.right.n[]
    # Iterate over the left matches that the change can affect: for :no and :any, only
    # those that can join, which have the same key; for :all and :notall, all of them, as
    # n went up for every one
    for left_match in existential_candidates(target, right_match)
        # Join left and right matches
        joined_match = join_matches(left_match, right_match, target)
        # Update the left match count, which either stays the same or goes up by 1
        if !isnothing(joined_match)
            increment!(target.counts, left_match)
        end
        count = target.counts[left_match]
        # Process the existential
        if target.existential === :no
            if !isnothing(joined_match) && count == 1 # count went from 0 to 1
                unpropagate_match_to_successors(left_match, target)
            end
        elseif target.existential === :any
            if !isnothing(joined_match) && count == 1 # count went from 0 to 1
                propagate_match_to_successors(left_match, target)
            end
        elseif target.existential === :all
            if isnothing(joined_match) && count == n - 1 # count went from n to n - 1
                unpropagate_match_to_successors(left_match, target)
            end
        elseif target.existential === :notall
            if isnothing(joined_match) && count == n - 1 # count went from n to n - 1
                propagate_match_to_successors(left_match, target)
            end
        else
            error("Unknown existential $(target.existential)")
        end
    end
end

"""
    existential_candidates(target::ExistentialJoinNode, right_match::Match)

Return the left matches of an existential join node whose state a change to `right_match`
can affect. For `:no` and `:any`, only a left match that joins with it has its count
changed, so they are those with its key. For `:all` and `:notall`, the number of facts in
the match node changes too, which affects every left match.
"""
existential_candidates(target::ExistentialJoinNode, right_match::Match) =
    target.existential in (:all, :notall) ? target.left.matches :
    candidates(target.memory.left, target.memory, right_match)

"""
    propagate_match(match::Match, source::JoinNode, target::BindingJoinNode)

Propagate a match from a join node to a binding join node.
"""
function propagate_match(left_match::Match, source::JoinNode, target::BindingJoinNode)
    request_goal!(left_match, target)
    memory = target.memory
    remember!(memory.left, memory, left_match)
    # Join it with the right matches with the same key, which are the only ones that can
    for right_match in candidates(memory.right, memory, left_match)
        # Join left and right matches
        joined_match = join_matches(left_match, right_match, target)
        if isnothing(joined_match)
            continue
        end
        propagate_match_to_successors(joined_match, target)
    end
end

"""
    propagate_match(match::Match, source::JoinNode, target::ExistentialJoinNode)

Propagate a match from a join node to an existential join node.
"""
function propagate_match(left_match::Match, source::JoinNode, target::ExistentialJoinNode)
    request_goal!(left_match, target)
    memory = target.memory
    remember!(memory.left, memory, left_match)
    # Get universe count (n) from the match node
    n = target.right.n[]
    # Compute join count, from the right matches with the same key, which are the only ones
    # that can join
    count = 0
    for right_match in candidates(memory.right, memory, left_match)
        # Join left and right matches
        joined_match = join_matches(left_match, right_match, target)
        # Update the left match count
        if !isnothing(joined_match)
            count += 1
        end
    end
    # Store join count
    target.counts.table[left_match] = count
    # Process the existential
    if target.existential === :no
        if count == 0
            propagate_match_to_successors(left_match, target)
        end
    elseif target.existential === :any
        if count > 0
            propagate_match_to_successors(left_match, target)
        end
    elseif target.existential === :all
        if count == n
            propagate_match_to_successors(left_match, target)
        end
    elseif target.existential === :notall
        if count < n
            propagate_match_to_successors(left_match, target)
        end
    else
       error("Unknown existential $(target.existential)")
    end
end

"""
    propagate_match(match::Match, ::JoinNode, rule_node::RuleNode)

Propagate a match from a join node to a rule node.
"""
function propagate_match(match::Match, source::JoinNode, rule_node::RuleNode)
    priority = rule_node.rule.priority
    inference = active_inference()
    strategy = inference.strategy
    # Every rule instance has a sequence number, so the oldest and newest are known
    seq = inference.next_instance_seq
    inference.next_instance_seq += 1
    # The sort key, and whether the highest key runs first
    if strategy === :breadth
        key, highest_first = seq, false
    elseif strategy === :depth
        key, highest_first = seq, true
    elseif strategy === :random
        key, highest_first = rand(Int64), false
    elseif strategy === :complexity
        key, highest_first = rule_node.rule.specificity, true
    elseif strategy === :simplicity
        key, highest_first = rule_node.rule.specificity, false
    elseif strategy === :order
        key, highest_first = rule_node.rule.order, false
    else
        error("Unknown strategy: $strategy")
    end
    # Among instances with the same key, a new one goes last, or first if when_equal is
    # :before
    place = (highest_first ? -key : key, inference.when_equal === :before ? -seq : seq)
    rule_instance = RuleInstance(rule_node, priority, key, rule_node.rule, match, place)
    agenda_add!(rule_instance)
    add_match(match, rule_node)
end

# ------------------------------------------------------------------------------
# Propagate Nonmatch
#
# Nonmatches are only propagated from a match nodes to join nodes. Only left
# matches are propagated out due to existentials.
#
# - Propagate nonmatch from match node to binding join node
# - Propagate nonmatch from match node to existential join node
# ------------------------------------------------------------------------------

function propagate_nonmatch end

"""
    propagate_nonmatch_to_successors(match_node::MatchNode)

Propagate nonmatch to successor nodes.
"""
function propagate_nonmatch_to_successors(match_node::MatchNode)
    # Propagate nonmatch to successor nodes
    for successor in match_node.successors
        # Dispatch to appropriate propagater
        propagate_nonmatch(match_node, successor)
    end
    return nothing
end

"""
    propagate_nonmatch(source::MatchNode, target::BindingJoinNode)

Propagate a nonmatch from a match node to a binding join node. There is nothing
to do, but may occur because of match node reuse.
"""
function propagate_nonmatch(source::MatchNode, target::BindingJoinNode)
    return nothing
end

"""
    propagate_nonmatch(::MatchNode, target::ExistentialJoinNode)

Propagate a nonmatch from a match node to an ExistentialJoinNode join node.

1. Get match count from the match node, which went up by 1
2. Iterate over all join node left matches (from left join node):
   - Get the join count for the left match, which did not change
   - Process the existential

Existential processing in a join node is based on the inferred change in join
count for the joined match as shown in the following table. Note that it is the
left match that is propagated not the joined match.
```
existential | count | interpretation
------------+-------+-------------------------------------------
no          | N/A   | count stayed the same
            |       | do nothing
------------+-------+-------------------------------------------
any         | N/A   | count stayed the same
            |       | do nothing
------------+-------+-------------------------------------------
all         | n - 1 | count went from n to n - 1
            |       | unpropagate left match to successors
------------+-------+-------------------------------------------
notall      | n - 1 | count went from n to n - 1
            |       | propagate left match to successors
------------+-------+-------------------------------------------
```
"""
function propagate_nonmatch(source::MatchNode, target::ExistentialJoinNode)
    # Only :all and :notall depend on n, so nothing changes for :no and :any
    target.existential in (:all, :notall) || return nothing
    # Get match count from the match node, which went up by 1
    # Note: n went from n to n + 1 but count did not change
    n = target.right.n[]
    # Iterate over all join node left matches (from left join node)
    for left_match in target.left.matches
        # Get the join count for the left match
        count = target.counts[left_match]
        # Process the existential
        if target.existential === :all
            if count == n - 1 # count went from n to n - 1
                unpropagate_match_to_successors(left_match, target)
            end
        elseif target.existential === :notall
            if count == n - 1 # count went from n to n - 1
                propagate_match_to_successors(left_match, target)
            end
        else
            error("Unknown existential $(target.existential)")
        end
    end
end

# ------------------------------------------------------------------------------
# Unpropagate Match
# ------------------------------------------------------------------------------

function unpropagate_match end

"""
    unpropagate_match_to_successors(match::Match, node::AbstractNode)

Remove match from node matches and unpropagate it to the node successors.
"""
function unpropagate_match_to_successors(match::Match, node::AbstractNode)
    # Remove match from node matches
    remove_match(match, node)
    # Propagate match to successor nodes
    for successor in node.successors
        # Dispatch to appropriate unpropagator
        unpropagate_match(match, node, successor)
    end
    return nothing
end

"""
    unpropagate_match(right_match::Match, source::MatchNode, target::BindingJoinNode)
"""
function unpropagate_match(right_match::Match, source::MatchNode, target::BindingJoinNode)
    # The node indexes the matches joined from each right match, by its one assertion or goal
    for joined_match in take_bucket!(target.by_right, right_seq(right_match))
        unpropagate_match_to_successors(joined_match, target)
    end
end

"""
    unpropagate_match(right_match::Match, source::MatchNode, target::ExistentialJoinNode)

Unpropagate a match from a match node to an existential join node.
"""
function unpropagate_match(right_match::Match, source::MatchNode, target::ExistentialJoinNode)
    # The match node has already removed the right match from the target's memory
    # Get universe count (n) from the match node - went down by 1
    n = target.right.n[]
    # Iterate over the left matches that the change can affect, as when it was added
    for left_match in existential_candidates(target, right_match)
        # Join left and right matches
        joined_match = join_matches(left_match, right_match, target)
        # Update the left match count (either stay the same or go down by 1)
        if !isnothing(joined_match)
            decrement!(target.counts, left_match)
        end
        count = target.counts[left_match]
        # Process the existential
        if target.existential === :no
            if !isnothing(joined_match) && count == 0 # count went from 1 to 0
                propagate_match_to_successors(left_match, target)
            end
        elseif target.existential === :any
            if !isnothing(joined_match) && count == 0 # count went from 1 to 0
                unpropagate_match_to_successors(left_match, target)
            end
        elseif target.existential === :all
            if isnothing(joined_match) && count == n # count went from n - 1 to n
                propagate_match_to_successors(left_match, target)
            end
        elseif target.existential === :notall
            if isnothing(joined_match) && count == n # count went from n - 1 to n
                unpropagate_match_to_successors(left_match, target)
            end
        else
            error("Unknown existential $(target.existential)")
        end
    end
end

"""
    unpropagate_match(match::Match, source::JoinNode, target::BindingJoinNode)

Unpropagate a left match from a join node to a binding join node: remove the matches
joined from it, which the node indexes by the left match's assertions.
"""
function unpropagate_match(match::Match, source::JoinNode, target::BindingJoinNode)
    forget!(target.memory.left, target.memory, match)
    for joined_match in take_bucket!(target.by_left, match_key(match))
        unpropagate_match_to_successors(joined_match, target)
    end
end

"""
    unpropagate_match(match::Match, source::JoinNode, target::ExistentialJoinNode)

Unpropagate a left match from a join node to an existential join node. The node passes on
its left matches unchanged, so the only match to remove is the left match itself.
"""
function unpropagate_match(match::Match, source::JoinNode, target::ExistentialJoinNode)
    forget!(target.memory.left, target.memory, match)
    delete!(target.counts, match)
    match ∈ target.matches && unpropagate_match_to_successors(match, target)
    return nothing
end

function unpropagate_match(match::Match, source::JoinNode, target::RuleNode)
    # The match may have been removed because the rule instance has already
    # executed. This is not an error or unexpected.
    if match ∈ target.matches
        # Remove match from node matches
        remove_match(match, target)
        # Remove from agenda.
        agenda_remove!(target, match)
    end
end

# ------------------------------------------------------------------------------
# Unpropagate Nonmatch
#
# Nonmatches are only unpropagated from a match nodes to join nodes. Only left
# matches are propagated out due to existentials.
# ------------------------------------------------------------------------------

function unpropagate_nonmatch end

"""
    unpropagate_nonmatch_to_successors(match_node::MatchNode)

Unpropagate a nonmatch to successor nodes.
"""
function unpropagate_nonmatch_to_successors(match_node::MatchNode)
    for successor in match_node.successors
        # Dispatch to the appropriate unpropagator
        unpropagate_nonmatch(match_node, successor)
    end
end

"""
    unpropagate_nonmatch(::MatchNode, join_node::BindingJoinNode)

Unpropagate a nonmatch from a binding join node.
"""
function unpropagate_nonmatch(source::MatchNode, join_node::BindingJoinNode)
    return nothing
end

"""
    unpropagate_nonmatch(::MatchNode, join_node::ExistentialJoinNode)

Unpropagate a nonmatch from an existential join node.
"""
function unpropagate_nonmatch(source::MatchNode, join_node::ExistentialJoinNode)
    # Only :all and :notall depend on n, so nothing changes for :no and :any
    join_node.existential in (:all, :notall) || return nothing
    # Get match count (n) from the match node
    # Note: n went from n + 1 to n but count did not change
    n = join_node.right.n[]
    # Iterate over all join node left matches (from left join node)
    for left_match in join_node.left.matches
        count = join_node.counts[left_match]
        # Process the existential: every fact now joins, as n of n + 1 did before and n of
        # n do now
        if join_node.existential === :all
            if count == n
                propagate_match_to_successors(left_match, join_node)
            end
        elseif join_node.existential === :notall
            if count == n
                unpropagate_match_to_successors(left_match, join_node)
            end
        else
            error("Unknown existential $(join_node.existential)")
        end
    end
end

# ------------------------------------------------------------------------------
#
# Join
#
# ------------------------------------------------------------------------------

"""
    join_matches(left_match::Match, right_match::Match, join_node::JoinNode)

Join two matches and return the joined match, or nothing if they do not join. Variables
bound in both matches must have the same value, compared as [`unify`](@ref) does, and the
join node's constraint functions must all be true.

The joined match's assertions are those of the right match followed by those of the left
match.
"""
function join_matches(left_match::Match, right_match::Match, join_node::JoinNode)
    for (key, value) in right_match.bindings
        if haskey(left_match.bindings, key) && !samevalue(value, left_match.bindings[key])
            return nothing
        end
    end
    assertions = (right_match.assertions..., left_match.assertions...)
    bindings = merge_bindings(left_match.bindings, right_match.bindings)
    for func in join_node.join_functions
        check_constraint(func, bindings) || return nothing
    end
    # At most one of them has a goal: a backward rule's goal match, or a left match from it
    goal = isnothing(right_match.goal) ? left_match.goal : right_match.goal
    joined_match = Match(assertions, bindings, goal)
    return joined_match
end

# ------------------------------------------------------------------------------
#
# Rule Instances (also see rule.jl)
#
# ------------------------------------------------------------------------------

"""
Execute a rule instance by applying the rule action to the values of its action
variables, in order, from the instance bindings.
"""
function apply(rule_instance::RuleInstance)
    rule = rule_instance.rule
    bindings = rule_instance.match.bindings
    # All the clauses of a rule share its action variables
    variables = isempty(rule.preconditions) ? Symbol[] :
                first(rule.preconditions).clause.action_variables
    apply(rule, Any[bindings[v] for v in variables]) # from Rule_DSL.jl
end

# ------------------------------------------------------------------------------
#
# Agenda Maintenance
#
# ------------------------------------------------------------------------------

"""
    agenda_for(inference::Inference, rule::Rule)

Return the agenda for the instances of `rule`: `inference.backward_agenda` for a backward
rule, whose instances all run before any forward one, and `inference.agenda` otherwise.
"""
agenda_for(inference::Inference, rule::Rule) =
    rule.direction === :backward ? inference.backward_agenda : inference.agenda

"""
    agenda_add!(rule_instance::RuleInstance)

Add a rule instance to the agenda, at its place in the queue for its priority, and record
it in its rule node.
"""
function agenda_add!(rule_instance::RuleInstance)
    @inference_trace("==> $rule_instance")
    inference = active_inference()
    queue = get!(AgendaQueue, agenda_for(inference, rule_instance.rule), rule_instance.priority)
    push!(queue, rule_instance)
    rule_instance.rule_node.instances[rule_instance.match] = rule_instance
    log_agenda_change(:add, rule_instance)
end

"Add a change to the agenda log of the current inference, if it is logging changes."
function log_agenda_change(op::Symbol, rule_instance::RuleInstance)
    log = active_inference().agenda_log
    isnothing(log) || push!(log, (op, rule_instance))
    return nothing
end

"""
    undo_agenda_changes!(inference::Inference, log::Vector{AgendaChange})

Undo the agenda changes in `log`, newest first, and the rule node matches that go with
them. This puts every rule instance back where it was, as its place is part of it, and
removes any that were added.
"""
function undo_agenda_changes!(inference::Inference, log::Vector{AgendaChange})
    for (op, rule_instance) in Iterators.reverse(log)
        queue = agenda_for(inference, rule_instance.rule)[rule_instance.priority]
        rule_node, match = rule_instance.rule_node, rule_instance.match
        if op === :add
            rule_instance in queue || error("agenda log does not match the agenda")
            delete!(queue, rule_instance)
            delete!(rule_node.instances, match)
            remove_match(match, rule_node)
        else
            push!(queue, rule_instance)
            rule_node.instances[match] = rule_instance
            add_match(match, rule_node)
        end
    end
    return nothing
end

"""
    agenda_remove!(rule_node::RuleNode, match::Match)

Remove the instance of the rule node's rule for the given match from the agenda.

1. Find the rule instance, which the rule node records
2. If not found:
   - Log "agenda_remove!: No matching rule instance on agenda" rule.name match
   - Return nothing
3. Trace "<== <rule instance>"
4. Delete the rule instance
"""
function agenda_remove!(rule_node::RuleNode, match::Match)
    # Find the rule instance
    found = pop!(rule_node.instances, match, nothing)
    if isnothing(found)
        @info "agenda_remove!: No matching rule instance on agenda" rule_node.rule.name match
        return nothing
    end
    rule_instance = found::RuleInstance
    # Trace "<== <rule instance>"
    @inference_trace("<== $rule_instance")
    # Delete the rule instance
    inference = active_inference()
    delete!(agenda_for(inference, rule_instance.rule)[rule_instance.priority], rule_instance)
    log_agenda_change(:remove, rule_instance)
end

"""
    next_instance(inference::Inference; backward_only=false)

Remove and return the next rule instance to run: the first of the highest priority on the
backward agenda, if there is one, and otherwise the first of the highest priority on the
forward agenda, unless `backward_only`. Return `nothing` if there is none.
"""
function next_instance(inference::Inference; backward_only=false)
    agendas = backward_only ? (inference.backward_agenda,) :
                              (inference.backward_agenda, inference.agenda)
    for agenda in agendas, queue in values(agenda)
        isempty(queue) || return popfirst!(queue)
    end
    return nothing
end

"""
    run_instance!(inference::Inference, rule_instance::RuleInstance)

Run a rule instance that has been taken off the agenda: count the cycle, remove its match
from its rule node, and run it.

A backward rule instance first asserts its goal, with the instance's bindings substituted.
If the goal still has a variable, it traces `--- skip <instance>: <variable> is unbound`
and does nothing else. Otherwise it keeps its match among the rule node's spent matches,
by the fact it proved, and then runs the action, if the rule has one.
"""
function run_instance!(inference::Inference, rule_instance::RuleInstance)
    rule, rule_node, match = rule_instance.rule, rule_instance.rule_node, rule_instance.match
    inference.cycle += 1
    @inference_trace("--- $(inference.cycle): $(rule.name) ---")
    @inference_trace("<== $rule_instance")
    remove_match(match, rule_node)
    delete!(rule_node.instances, match)
    if rule.direction === :backward
        goal = substitute(rule.preconditions[1].match_pattern, match.bindings)
        if !isground(goal)
            unbound = first(item for item in values(goal.arguments)
                            if isvariable(item) || iswildcard(item) || isdunderwildcard(item))
            @inference_trace("--- skip $rule_instance: $unbound is unbound")
            return nothing
        end
        assertion = assert(Fact(goal.predicate, goal.arguments))
        push!(get!(Vector{Match}, rule_node.spent, assertion.fact), match)
    end
    isnothing(rule.action) || apply(rule_instance)
    return nothing
end

"""
    reprove!(inference::Inference, goal::Pattern)

Put back on the agenda, as new instances, the spent matches of backward rules that proved a
fact that matches `goal` and has since been retracted, if they still match, so that the
fact can be proved again. This is done when the goal is wanted again, rather than when the
fact is retracted, so that a rule that consumes a proved fact doesn't get it back at once.
"""
function reprove!(inference::Inference, goal::Pattern)
    for rule_node in inference.rule_nodes
        isempty(rule_node.spent) && continue
        for (fact, matches) in collect(rule_node.spent)
            haskey(inference.assertion_index, fact) && continue
            isnothing(unify(goal, fact)) && continue
            delete!(rule_node.spent, fact)
            for match in matches
                match in rule_node.join_node.matches || continue
                haskey(rule_node.instances, match) && continue
                propagate_match(match, rule_node.join_node, rule_node)
            end
        end
    end
    return nothing
end

"""
    begin_inference!(inference::Inference)

Propagate a null match from the initial join node, and post the goals that come of it,
unless an earlier call has already done so.
"""
function begin_inference!(inference::Inference)
    if isempty(inference.initial_join.matches)
        propagate_match_to_successors(null_match, inference.initial_join)
        send_goals!(inference)
        throw_constraint_error("while starting the inference")
    end
    return nothing
end

"""
    start_inference(inference::Inference=active_inference(); iterations=nothing)

Execute the main loop for `inference`, which is the current inference while it runs. Rule
instances are executed until the agenda is empty or, if `iterations` is given, that many
have been executed in this call. Backward rule instances all run before any forward one.
While the loop runs, `inference.running` is `true`.

Return the status given to [`stop_simulation`](@ref), [`succeed`](@ref), or
[`fail`](@ref) if a rule calls one of them, and `nothing` otherwise. Any other error is
thrown to the caller.
"""
function start_inference(inference::Inference=active_inference(); iterations=nothing)
    @inference inference begin
        @inference_trace("--- Start Inference ---")
        begin_inference!(inference)
        # Main loop
        running = inference.running
        inference.running = true
        try
            fired = 0
            cont = true
            while cont && (isnothing(iterations) || fired < iterations)
                cont = false
                rule_instance = next_instance(inference)
                isnothing(rule_instance) && break
                fired += 1
                run_instance!(inference, rule_instance)
                cont = true
            end
            return nothing
        catch e
            isa(e, StopSimulation) || rethrow()
            @inference_trace("--- End Inference (status = $(e.status)) ---")
            return e.status
        finally
            inference.running = running
        end
    end
end

#-------------------------------------------------------------------------------
#
# Graph the rule network
#
#-------------------------------------------------------------------------------

"""
    dot_label(lines...)

Return a quoted GraphViz string for a label with the given lines. Backslashes and quotes
in the lines are escaped, so that a string constant in a pattern doesn't end the label.
"""
function dot_label(lines...)
    escaped = (replace(string(line), '\\' => "\\\\", '"' => "\\\"") for line in lines)
    return "\"" * join(escaped, "\\n") * "\""
end

"""
    graph_network(filename; title="")

Generate a GraphViz dot file with the given file name to visualize the rule
network of the current inference, optionally specifying a title for the graph.
"""
function graph_network(filename; title="")
    inference = active_inference()
    node_table = Set{UInt64}()
    edge_table = Set{Tuple{UInt64, UInt64}}()
    open(filename, "w") do f
        println(f, "digraph G {")
        if length(title) != 0
            println(f, "  label=$(dot_label(title));")
            println(f,"  labelloc=t;")
            println(f,"  fontsize=24;")
        end
        for rule_node in inference.rule_nodes
            label = dot_label("$(rule_node.id): $(rule_node.rule.name)")
            shape = rule_node.rule.direction === :forward ? "invhouse" : "house"
            println(f, "  node$(objectid(rule_node)) [shape=$shape, label=$label];")
            graph_join_node(f, rule_node.join_node, rule_node, node_table, edge_table)
        end
        println(f, "}")
    end
end

"Generate dot input for a binding join node."
function graph_join_node(f, join_node::BindingJoinNode, successor_node::AbstractNode,
                         node_table::Set{UInt64}, edge_table::Set{Tuple{UInt64, UInt64}})
    id = objectid(join_node)
    if id ∉ node_table
        lines = ["$(join_node.id): join"]
        if !isnothing(join_node.right)
            clause = join_node.right.precondition.clause
            push!(lines, (repr(expr) for expr in clause.join_constraints)...)
        end
        println(f, "  node$id [label=$(dot_label(lines...))];")
    end
    graph_join_edge(f, join_node, successor_node, edge_table)
    if !isnothing(join_node.left)
        graph_join_node(f, join_node.left, join_node, node_table, edge_table)
    end
    if !isnothing(join_node.right)
        graph_match_node(f, join_node.right, join_node, node_table, edge_table)
    end
    push!(node_table, id)
end

"Generate dot input for an existential join node."
function graph_join_node(f, join_node::ExistentialJoinNode, successor_node::AbstractNode,
                         node_table::Set{UInt64}, edge_table::Set{Tuple{UInt64, UInt64}})
    id = objectid(join_node)
    if id ∉ node_table
        lines = ["$(join_node.id): join ($(join_node.existential))"]
        if !isnothing(join_node.right)
            clause = join_node.right.precondition.clause
            push!(lines, (repr(expr) for expr in clause.join_constraints)...)
        end
        println(f, "  node$id [label=$(dot_label(lines...))];")
    end
    graph_join_edge(f, join_node, successor_node, edge_table)
    if !isnothing(join_node.left)
        graph_join_node(f, join_node.left, join_node, node_table, edge_table)
    end
    if !isnothing(join_node.right)
        graph_match_node(f, join_node.right, join_node, node_table, edge_table)
    end
    push!(node_table, id)
end

"""
Generate dot input for the edge from a join node to a successor, unless it has been
generated already. An edge that more than one rule uses is labeled with how many.
"""
function graph_join_edge(f, join_node::JoinNode, successor_node::AbstractNode,
                         edge_table::Set{Tuple{UInt64, UInt64}})
    edge = (objectid(join_node), objectid(successor_node))
    edge ∈ edge_table && return nothing
    weight = join_node.edge_weights[successor_node]
    label = weight == 1 ? "" : " [label = \"$weight\"]"
    println(f, "  node$(edge[1]) -> node$(edge[2])$label")
    push!(edge_table, edge)
    return nothing
end

"Generate dot input for a match node."
function graph_match_node(f, match_node::MatchNode, successor_node::AbstractNode,
                          node_table::Set{UInt64}, edge_table::Set{Tuple{UInt64, UInt64}})
    id = objectid(match_node)
    if id ∉ node_table
        precondition = match_node.precondition
        clause = precondition.clause
        shape = precondition.goal ? "hexagon" : "box"
        pattern = repr(precondition.match_pattern)
        if !isnothing(precondition.variable)
            pattern = "$(precondition.variable) = $pattern"
        end
        label = dot_label("$(match_node.id): $pattern",
                          (repr(expr) for expr in clause.match_constraints)...)
        println(f, "  node$id [shape=$shape, label=$label];")
    end
    if (id, objectid(successor_node)) ∉ edge_table
        println(f, "  node$id -> node$(objectid(successor_node))")
        push!(edge_table, (id, objectid(successor_node)))
    end
    push!(node_table, id)
end