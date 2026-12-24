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

```text
# Working Memory
parents(milton, margaret, bertie)
parents(gloria, della, william)
parents(doug, gloria, milton)
parents(michael, josie, doug)
```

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

## Forward-Chaining (Data-Driven)

![Forward chaining from the parents facts. R1 derives ancestor(milton, margaret) and ancestor(milton, bertie) from parents(milton, margaret, bertie), and ancestor(doug, gloria) and ancestor(doug, milton) from parents(doug, gloria, milton). R3 then derives ancestor(doug, bertie) from ancestor(milton, bertie) and parents(doug, gloria, milton).](figures/ancestors-forward.dot.png)

## Backward-Chaining (Goal-Driven)

![The same derivations followed backward, with each arrow running from a conclusion to what it depends on. The goal ancestor(doug, bertie) leads by R3 to ancestor(milton, bertie) and parents(doug, gloria, milton), and each of the other ancestor facts leads by R1 to the parents fact it comes from.](figures/ancestors-backward.dot.png)
