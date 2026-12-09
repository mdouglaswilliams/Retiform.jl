#   ____        _      _____             _               _ _   |  Julia Rules Engine
#  |  _ \ _   _| | ___| ____|_ __   __ _(_)_ __   ___   (_) |  |  
#  | |_) | | | | |/ _ \  _| | '_ \ / _` | | '_ \ / _ \  | | |  |  M. Douglas Williams
#  |  _ <| |_| | |  __/ |___| | | | (_| | | | | |  __/_ | | |  |  and other contributors
#  |_| \_\\__,_|_|\___|_____|_| |_|\__, |_|_| |_|\___(_)/ |_|  |  
#                                  |___/              |__/     |  
#
# A Hybrid Forward and Backward Chaining Rule-Based Inference Engine and Language in Julia
#
# Licensed under the MIT License. See LICENSE.md file in the project root for full license
# information.

"""
    Template(predicate::Symbol, fields, defaults::NamedTuple)

The fields of the facts with a predicate, as declared by [`@template`](@ref). `fields` are
the names of all the fields, in the order they were declared, which is the order they are
shown in, and `defaults` the values of those that have a default. A field without a
default must be given in every fact.

A template is applied to each fact with its predicate that is asserted after its ruleset
is activated: see [`apply_template`](@ref RuleEngine.apply_template).
"""
struct Template
    predicate::Symbol
    fields::Tuple{Vararg{Symbol}}
    defaults::NamedTuple

    function Template(predicate::Symbol, fields, defaults::NamedTuple)
        fields = Tuple{Vararg{Symbol}}(fields)
        allunique(fields) || throw(ArgumentError("Each field can only be given once"))
        keys(defaults) ⊆ fields ||
            throw(ArgumentError("Defaults must be for fields of the template"))
        new(predicate, fields, isempty(defaults) ? NamedTuple() : sort_fields(defaults))
    end
end

# Templates are equal if they have the same fields, in any order, and the same defaults,
# compared as facts are.
Base.:(==)(x::Template, y::Template) =
    x.predicate === y.predicate && issetequal(x.fields, y.fields) &&
    samearguments(isequal, x.defaults, y.defaults)
Base.hash(x::Template, h::UInt) =
    hash(sort!(collect(x.fields)), hash(x.predicate, hash(Template, h)))

function Base.show(io::IO, x::Template)
    print(io, x.predicate, '(')
    for (i, name) in enumerate(x.fields)
        i > 1 && print(io, ", ")
        print(io, name)
        if haskey(x.defaults, name)
            print(io, '=')
            show_argument(io, getfield(x.defaults, name))
        end
    end
    print(io, ')')
end

"""
    apply_template(template::Template, fact::Fact)::Fact

Return `fact` with the template's defaults for any fields it does not give. Throws an
`ArgumentError` if the fact has positional arguments, a field the template does not have,
or no value for a field without a default. A fact with no arguments, such as `person()`,
has no fields, so it is given all the defaults.
"""
function apply_template(template::Template, fact::Fact)::Fact
    fields = fact.arguments
    if fields isa Tuple
        isempty(fields) ||
            throw(ArgumentError("The facts of $(template.predicate) must have fields, " *
                                "as it has the template $template, given $fact"))
        fields = NamedTuple()
    end
    unknown = setdiff(keys(fields), template.fields)
    isempty(unknown) ||
        throw(ArgumentError("$fact has $(field_list(unknown)), which the template " *
                            "$template does not have"))
    filled = merge(template.defaults, fields)
    missing_fields = setdiff(template.fields, keys(filled))
    isempty(missing_fields) ||
        throw(ArgumentError("$fact has no value for $(field_list(missing_fields)), " *
                            "which the template $template has no default for"))
    length(filled) == length(fields) && fact.arguments isa NamedTuple && return fact
    return Fact(fact.predicate, filled)
end

"""
    check_pattern(template::Template, pattern::Pattern)

Throw an `ArgumentError` if `pattern` can't match a fact of `template`: it has positional
arguments, or a field the template does not have.
"""
function check_pattern(template::Template, pattern::Pattern)
    fields = pattern.arguments
    fields isa NamedTuple ||
        throw(ArgumentError("The pattern $pattern must have fields, as $(pattern.predicate) " *
                            "has the template $template. To match any of its facts, " *
                            "use a field with the value _."))
    unknown = setdiff(keys(fields), template.fields)
    isempty(unknown) ||
        throw(ArgumentError("The pattern $pattern has $(field_list(unknown)), which the " *
                            "template $template does not have"))
    return nothing
end

"Return a list of field names for a message, such as `the field age` or `the fields a, b`."
field_list(names) = length(names) == 1 ? "the field $(only(names))" :
                                         "the fields $(join(names, ", "))"
