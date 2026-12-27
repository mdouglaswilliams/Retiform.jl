# Background

Rule-based inference systems are built using rules like the following, each of which has
zero or more *antecedents* (or *ifs*) and one or more *consequents* (or *thens*):

```text
Rn  If    if1
          if2
          ...
    then  then1
          then2
          ...
```

## Facts and Assertions

A statement that something is true, such as "Dobby has a long neck," or "Dobby is a
giraffe," is an *assertion*. A *fact* is something that is known to be true, while an
assertion is a statement that something is a fact. Therefore, an assertion can be false,
but facts are inherently true (and thus cannot be false). In a rule-based system, each
*if* is a pattern that may possibly match one or more of the assertions in a set of
assertions. The set of assertions in a rule-based system is generally called *working
memory*.

In many rule-based systems, the *then* expressions specify new assertions to be
added into working memory, and the rule-based system is known as an *inference system*.
Generally, inference is the broad act of drawing a conclusion from evidence or clues,
while deduction is a specific, strict type of inference where true premises guarantee a
true conclusion. Many authors use the term *deduction system* here, but we use the more
general term because assertions are not known absolutely to be true and conclusions are
therefore not guaranteed to be true.

In an inference system, the accepted terminology is to refer to the *if* patterns as
antecedents and the *then* patterns as consequents as shown in the figure below.

![A rule drawn as an AND gate. The antecedents, if₁ to ifₙ, are its inputs on the left, and the consequents, then₁ to thenₘ, are its outputs on the right.](figures/Rule.png)

Note that the symbology above implies an AND operation among the antecedents. That is,

```text
Rn  If    if1 AND
          if2 AND
          ...
    then  then1
          then2
          ...
```

This means that all of the antecedents must be true for the rule to apply. It may be
convenient to consider the addition of OR operations. Such as,

```text
Rn  If    if1 AND
          (if2 OR if3)
    then  then1
          then2
          ...
```

But this is equivalent to two separate rules with both having the same consequents and
either one able to be applied.

```text
Rn1  If    if1 AND
           if2
     then  then1
           then2
           ...

Rn2  If    if1 AND
           if3
     then  then1
           then2
           ...
```

Therefore, without loss of generality, the AND operation is omitted and its existence is
implied.

## Example

### Assertions

Consider a simple ancestry inference system. Each assertion in working memory is a
`parents` fact of the form `parents(<name>, <mother>, <father>)`. This predicate format is
positional and the order of the predicate arguments is important and can be read as
"`<mother>` and `<father>` are the parents of `<name>`". Note that an alternative
named arguments form `parents(name=<name>, mother=<mother>, father=<father>)`, where the
order of the arguments is not important, could also have been used. Here is an example
ancestry working memory.

```text
# Working Memory
parents(milton, margaret, bertie)
parents(gloria, della, william)
parents(doug, gloria, milton)
parents(michael, josie, doug)
```

Here is a graphical representation of the ancestry data.

![A family tree, with arrows from parents to children: bertie and margaret are the parents of milton, della and william of gloria, milton and gloria of doug, and doug and josie of michael.](figures/ancestry.dot.png)

### Rules

Next we define a small set of rules to infer ancestry based on the `parents` facts stored
in working memory. This ancestry is asserted in working memory as `ancestor` facts of the
form `ancestor(<name>, <ancestor>)` and can be read as "`<ancestor>` is an ancestor of
`<name>`".

There are three rules in this sample rule set.

- `R1` infers that a person's mother and father are both ancestors of that person.
- `R2` infers that an ancestor of a person's mother is an ancestor of that person.
- `R3` infers that an ancestor of a person's father is an ancestor of that person.

In the antecedent patterns, variables are identifiers that begin with a question mark,
such as `?father`, and a wildcard is simply a single question mark, `?`.

```text
# Rules

# A person's mother and father are both ancestors
R1  If    parents(?name, ?mother, ?father)
    then  ancestor(?name, ?mother)
          ancestor(?name, ?father)

# An ancestor of a person's mother is an ancestor
R2  If    ancestor(?mother, ?ancestor)
          parents(?name, ?mother, ?)
    then  ancestor(?name, ?ancestor)

# An ancestor of a person's father is an ancestor
R3  If    ancestor(?father, ?ancestor)
          parents(?name, ?, ?father)
    then  ancestor(?name, ?ancestor)
```

Therefore, these rules can be read as:

- `R1` - If the parents of `?name` are `?mother` and `?father`, then `?mother` is an
  ancestor of `?name` and `?father` is an ancestor of `?name`.
- `R2` - If `?ancestor` is an ancestor of `?mother` and `?mother` is a parent of `?name`,
  then `?ancestor` is an ancestor of `?name`.
- `R3` - If `?ancestor` is an ancestor of `?father` and `?father` is a parent of `?name`,
  then `?ancestor` is an ancestor of `?name`.

Note that a set of rules is not an algorithm for solving a problem — determining ancestry
in this case. While the syntax of a rule is similar to that of an `if` statement in a
programming language, the semantics is different. Also, the order in which rule instances
are applied must be discovered dynamically by the inference engine — it is not simply a
series of `if` statements that are repeatedly executed in series.

## Inference

Inference in rule-based systems is the process an inference engine uses to apply rules to
known facts so it can derive new facts, trigger actions, or verify a goal. Instead of
running a rigid, step-by-step script, the system reasons over a rule set and working
memory (current assumptions and facts).

There are two rule chaining strategies used in rule-based inference.

- **Forward chaining (data-driven)**: Starts with known facts and fires rules to push
  toward conclusions. Great for monitoring, event processing, and fraud alerts where new
  data keeps arriving.
- **Backward chaining (goal-driven)**: Starts with a hypothesis or target question and
  works backward to see which facts or sub-goals would prove it. Strong for interactive
  diagnostics, eligibility checks, and logic programming (like Prolog).

**Comparison of rule chaining strategies**

| Aspect | Forward-Chaining | Backward Chaining |
| --- | --- | --- |
| Direction | Bottom-up (facts → conclusions) | Top-down (goal → supporting facts) |
| Search feel | Often breadth-like across matching rules | Often depth-first / recursive with backtracking |
| Compute & memory | Can derive extra, unused facts | Usually avoids irrelevant rules; risks loops/backtracking |
| Rule set scaling | Can slow down when checking many rules | Hard to manage if recursion/rules get tangled |

### Forward Chaining (Data-Driven)

Forward chaining is a data-driven (bottom-up) inference method that starts with known
facts and applies rules to deduce new conclusions.

**How Forward Chaining Works**

1. Start with facts: Load known facts into working memory.
2. Match rules: Find rules whose conditions are satisfied.
3. Fire & infer: Add derived conclusions as new facts.
4. Repeat: Continue until a target goal is reached or no new rules apply.

![Forward chaining from the parents facts. R1 derives ancestor(milton, margaret) and ancestor(milton, bertie) from parents(milton, margaret, bertie), and ancestor(doug, gloria) and ancestor(doug, milton) from parents(doug, gloria, milton). R3 then derives ancestor(doug, bertie) from ancestor(milton, bertie) and parents(doug, gloria, milton).](figures/ancestors-forward.dot.png)

### Backward Chaining (Goal-Driven)

Backward chaining is a goal-driven (top-down) method that starts with a hypothesis and
works backward through rules to verify supporting facts.

**How Backward Chaining Works**

1. Start with a goal: Pick a query or hypothesis to prove.
2. Find supporting rules: Look for rules whose THEN part matches the goal.
3. Decompose into sub-goals: Treat each IF condition as a new goal to verify (recursively,
   often with unification and backtracking).
4. Confirm or fail: If all sub-goals trace back to known facts, the goal holds.

![A goal tree for the goal ancestor(doug, bertie). There are four ways to prove it, and both ways of using R1 fail, because bertie is not one of doug's parents. R2 fails: it finds doug's mother, gloria, in parents(doug, gloria, milton), but bertie is not an ancestor of gloria. R3 succeeds: it finds doug's father, milton, in the same fact, and proves ancestor(milton, bertie) with R1 from parents(milton, margaret, bertie).](figures/ancestors-backward.dot.png)
