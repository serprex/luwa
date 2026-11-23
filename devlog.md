# luwa devlog

Imported from https://www.patreon.com/serprex (deactivated for inactivity).

## Day One

*2017-03-21* · https://www.patreon.com/serprex/posts/day-one-8510733

Yesteday I finally wrote a readme for my Befunge https://github.com/serprex/Befunge repo. It gave me some time to reflect, & based on the past few days beforehand I realized I should take a stab at trying to take my ideas on how to further optimize the WASM JIT to a more practical application: Lua

Lua's going to be a lot more work than Befunge. But maybe the value of this work will be worth it

I'm going to get my feet wet by starting with a parser in JS. I'm thinking I should have a tracing VM in wasm which eventually sends chunks of wasm back to JS land. Lazy compilation will need to stitch modules together. I'm going to have research various code layouts to see what clicks best with Firefox & Chrome. But I'm going to try not get ahead of myself. Parser first

https://github.com/serprex/luwa  [first commit](http:// https://github.com/serprex/luwa/commit/bc4991d193f333100bf8f0a5e5d95ca535c5e3b4271834c6ef5f138d4a228bb4) 

## Day Two

*2017-03-22* · https://www.patreon.com/serprex/posts/day-two-8524353

https://github.com/serprex/luwa/commit/3f0b3e552306560d1267dd16a895f31c76d7eb45032e55fbd49f753bde383f18

Started on parser portion. Shortcut taken with not parsing numbers is biting me. Still lots to put together. Still need to figure out how to refit these parser combinators to produce an AST rather than a bool. Not enough time in the day

## Day Three

*2017-03-23* · https://www.patreon.com/serprex/posts/day-three-8536428

https://github.com/serprex/luwa/commit/006fe07089fc554cb43a768d0562c5979b4a6c7dbf500ab6f4b10c26080fecce

'Parser Generator Combinators' seem much less aesthetical than 'Parser Combinators'. Somewhere out there someone worked them out in Java independently & called them AbstractParserFactoryFactory. Damn you Wittgenstein

I found myself rather annoyed writing this bit. Hours spent staring at the number 53 (token: .)

Whenever I search for parser combinator things it seems to pull up Scala questions on stackoverflow. This pushed me in the direction of using Builder immutably. Right now it's really just an int that changes, when it's throwing ASTs around I'll have to think of some way to share data. This doesn't seem most efficient

[Also I rewrote the lexer to be a giant loop switch rather than that regex split hack.](https://github.com/serprex/luwa/commit/b8c715462fac014ff56f7f9a3e8f338b81170e005b6b5eff9a9aeba5ffb16a83)  Moves all the strings/identifiers/numbers into tables & puts them behind bitflags. Much faster getting away from strings asap. A lot of tokenizers seem to like to create a bunch of objects with span info etc, but can't resist integer blobs

Wish I could've gotten an AST today but covering up gaps will have to do

## Day Four, belated

*2017-03-24* · https://www.patreon.com/serprex/posts/day-four-belated-8551066

[This AST is one messed up family tree.](https://github.com/serprex/luwa/commit/d481635c521e0c7a662f498803b488dda41f00082288d76d2f12318a92058d2f) Have been trying to iterate ideas on how to effectively group. Concept was forming yesterday but wanted a sober mind to verify & clean up in the morning. Simplified, the idea is that

local x = 5 + 6 + 2

Has an AST built up immutably by returning the root pointing at 2. 2's mother is +, +'s mother is 6, 6's mother is +, etc. Meanwhile fathering is a bit complicated: 2 & + share a father whoes father is shared with 6 (may have a bug right now where the father of 2 & + is 6)

\[local x = (5 \[+ (6 \[+ 2\])\])\]

The bracketing shows the father grouping. Going to have to figure out how to then extract the useful information based on block type next. [I recently helped refactor a shunting yard algorithm,](https://github.com/squiidz/yard/pull/2)  so hopefully I'll be freshened up enough to apply that to this messed up family tree

## Day Six

*2017-03-26* · https://www.patreon.com/serprex/posts/day-six-8570105

[I came up with a better parenting structure,](https://github.com/serprex/luwa/commit/7b823b56fd0ce12a883e3d16038867eb24ea1f5f77fdf74b6b5469dcca8007a7)[then I refactored seq2/seq3/seq4/seq5/seq6/seq7/seq8/seq9/seq10 into one function,](https://github.com/serprex/luwa/commit/90e34d1659868c37f4a7b9f2c176a9c032161d25508524d1c5b8431c4b1d4fd9)[then I went to mentor at HTML150,](https://twitter.com/theo_mart9/status/845765465209257986)[got to program Luwa some while there,](https://github.com/serprex/luwa/commit/18c9d81cf58729aed108fe2cd79b6c645568b37b3c419de1c06303e878bef071)[then I created brainfuckwebassembly,](https://github.com/serprex/brainwebfuckassembly)[before finally getting back on task & grinding away at AST processing & AST size reduction](https://github.com/serprex/luwa/commit/97d4d5035fcf2d6288dd550373691a262d4f365375442d89c4c144a97d613e6d) \#nohangover    

## Day Seven

*2017-03-27* · https://www.patreon.com/serprex/posts/day-seven-8579491

[Obligatory](https://www.youtube.com/watch?v=pyz6MnWFAIg)

[Moved bytecode gen out of ast.js](https://github.com/serprex/luwa/commit/e77427fbe1b7c2a575a0a62a7ee942d51f5a7e4ba03e610eea8ac563113e70e1) as codegen is pretty encapsulated from treegen & has grown to be more lines

[Refactor fathered & remove mothered while continuing to implement misc codegen](https://github.com/serprex/luwa/commit/d150c94c67e4cd055278d9fba52e7cde2f7ac20299fba9eb7409ed2c2ea8abf6), [whoops I broke makeChildren there](https://github.com/serprex/luwa/commit/54fb97ed5254b29a94f226dd49b427ce563d56d3163c7b18765f81e9cdf327ec) (so many fathereds..)

[Tried to optimize ast.Builder memory layout](https://github.com/serprex/luwa/commit/a351ab6322c1b7fd3d39dc61914ac8bc84578d377d0b7941334c3b3faaf2824d), Chrome didn't like it, Firefox didn't seem to care. I think it had negligible impact because it the redundancy of the Lexer reference has just been shifted to the generators' state. Really want a shared closure namespace somehow.. This is probably a bad change, will need to revisit at a later point

[More codegen, no more BREAK.](https://github.com/serprex/luwa/commit/2e92a4c6569dfdd3b1c68c44ffcce6cc8fc859c945e10ef0f3aa20f6d5058ea3) Plan is that functions will get their own Assembler contexts. Then it'll be trying to match Lua evaluation order (apparently that's unspecified, but de facto..), matching scope, adding in a manner to convert identifiers into strings to unify indexing, which'll remove TABLE\_SET. Oh & wrapping my head around multiple returns..

Feels like not much progress but this is a period of having to put in the grunt work to flesh out visitors, will probably have to rewrite it after too. Haven't tested bytecode gen at all

## Day Eight

*2017-03-28* · https://www.patreon.com/serprex/posts/day-eight-8593339

[Implemented for loops & genFuncname in half hour morning before work](https://github.com/serprex/luwa/commit/65a051b620800a1f1015d458104f8e0bd8cb42dd72a88830c05dfda9f93808ea), [got bc to build afterwards](https://github.com/serprex/luwa/commit/1cca7881d15908c4fd281b954b9f925fc09a7ffd4597541e2f034a40fd41a8a5), [spent a couple hours trying to micro optimize-- at least I implemented and/or](https://github.com/serprex/luwa/commit/1dc9b7a67aea47e21ee5f858ccb3ee119eb094c84e31ab5aea5750ac3d6b50d1), [then cut to the chase & implemented a broken eval alongside function defining & tail call opcode gen](https://github.com/serprex/luwa/commit/f3cf6c82f18ebd907bc701ac7e63565661017db2f154b6f3521b4936218900ab)

I was pretty disappointed that moving Builder to be defined in the parse closure in order to get an upval to lx proved a negative impact. I also tried rewriting Binop to use a hand rolled switch, negative impact there too. Probably because I didn't constant propagate the case values. Compile time is 90% ast.js

Operator precedence is nowhere to be seen. Probably best off working the rules into the grammar like the C standard listed out

Nothing to say about runbc. I feel getting bits onto the screen is an important step to any project, & I wasn't feeling it reading intermediate data structures off the console

A lot of this code is written knowing it's planned to be thrown away. I want the Lua stuff moving towards a point that it can be tested so that when I get to writing raw wast I can test for regressions

So my short term goals are: begin unit testing in node, operator precedence, continue working on implementing a more accurate vm class, which'll probably dig up bugs in bc. I might start on basic [metatable](https://www.lua.org/manual/5.3/manual.html#2.4) stuff, just to make sure the architecture fits it in. Rewriting ast.js can wait for when it won't be written in js; perhaps I'll look to create a wasm generator just for it. Again getting away from the short term..

## Day Nine

*2017-03-29* · https://www.patreon.com/serprex/posts/day-nine-8605641

[I couldn't build up the courage to take on operator precedence so I just implemented simple loop optimization in brainwebfuckassembly](https://github.com/serprex/brainwebfuckassembly/commit/62b7e2a6fe8e079eab50490397a7d8f831aa0cfd)

Did some reading on operator precedence. I was coming up with tree rewriting on paper, while leaning towards restructuring grammar to explicitly define precedence, but [precedence climbing](https://en.wikipedia.org/wiki/Operator-precedence_parser#Precedence_climbing_method)  just comes off as the *right way*. Meanwhile there's so much else to do. But I'd like to start by having arithmetic expressions working

I didn't expect to spend so long on the brainwebfuckassembly optimization. Unfortunately I also decided to finish off some vodka so I'll blame that for why it took me a couple hours to realize the mandelbrot program was having memory access errors because of \[\<\<+\>\>-\] *needing* one to only execute the move when the current cell is nonzero *(nb I went with bounds checking rather than zero checking. Maybe a mistake if caching the load)*. Oh well, it got Chrome to go from 2.5s to 2s for Mandel, so pretty good

## Day Ten

*2017-03-30* · https://www.patreon.com/serprex/posts/day-ten-8618790

Of course since I'm using generator combinators instead of recursive descent the pseudocode needs to be inverted into recursion as every yield needs to produce a different return. Wishing I had call/cc to invert this flow control

Lots of time taken up today with chopping wood & controller head aches

[So back to the inverted flow of control.](https://en.wikipedia.org/wiki/Operator-precedence_parser#Pseudo-code) It's the two assignments to rhs from calls to parse\_primary & parse\_expression\_1 which produce multiple results. I'm trying to sketch out how to reflow this on paper, whenever I go to paper I start wishing I had better hand writing, but idea is that the algorithm's idea is to somewhat delimit drops in operator precedence. So..

3 \* 5 + 2 -\> 3 \* 5 | + 2

Or,

3 \* 5 + 2 \* 7 -\> 3 \* 5 | + 2 \* 7

 Or,

3 \* 5 \* 2 + 7 -\> 3 \* 5 \* 2 | + 7

Or,

2 + 3 \* 4 \* 5 + 6 + 7 \* 8 + 9 -\> 2 + 3 \* 4 \* 5 | + 6 + 7 \* 8 | + 9

The issue is that by the time we reach a delimiting point (we'll use the first example for conciseness) we've constructed the tree to have 3 \* 5 already pointing to the main parent, yet to appease tree traversal we need 3 \* 5 to point to a shared father with + 2 which itself points to the top level Exp node

So right now 3 \* 5 + 2 produces (Where a: b means 'a fathers b')

Exp: 3 \* X

X: 5 + 2

& I want

Exp: X + 2

X: 3 \* 5

Which means tree rewriting. Either I break the rules carefully (I've already been considering how to reduce allocations since the lifetime of a node should end upon return of a yield), or I delay this until codegen. The nice thing about codegen is that that'd avoid this logic being done & then backtracked. As it's growing to be that this isn't going to be a most straight forward computation. The other idea rolling around is to try encode the grammar idea (as shown just atop the pseudo code I've already linked to on Wikipedia) into the combinator, seeking to skip the layers by specially encoding rules on the operator (ie if we hit an '&' then tunnel past operators such as \*) but I get the idea that that'll boil down to being one of these operator precedence algorithms all the same

If I defer this to codegen then I'll have to work out that these invalid trees are unique. ie that the computational order they designate is distinct from parenthesized expressions. I'm pretty sure that's the case since parentheses produce Value nodes where they'd otherwise not exist, eg

3 \* 5 + 2 -\> 3 \* X, X is Exp: 5 + 2 whereas 3 \* (5 + 2) -\> 3 \* X, X is Value: Y, Y is Exp: 5 + 2. Thus if I look explicitly for A op1 X, X is Exp: B op2 C, where op2 has lower precedence than op1, rewrite. Sounds simple yet here I am taking three days to get around to even trying it

## Day Eleven

*2017-03-31* · https://www.patreon.com/serprex/posts/day-eleven-8632947

[Code refactoring while implementing tree rewriting which doesn't work](https://github.com/serprex/luwa/commit/6ee32a1d829d9d5d154bc935c28aeb299b52b2617674dfb2b700aab906274799)

Issue is that 3 \* 2 + 4 + 5 is first rewritten to 3 \* (2 + 4) + 5 before rewriting multiplication. The addition rewriting on account of making operators left associative. Easiest fix is to run rewriting in order of precedence, but then I'm no better than encoding the precedence in the grammar. Better will be working out how to steal children since rewrites should never actually move Exp node, only Value nodes. Only hassle there is the complexity of drilling into Exp trees repeatedly to steal all their children. Really should just fit shunting yard into the tree rewriting. Blahh oh well there's progress it handles '3 \* 5 + 2' being 17 not 21

Fun line rewrite: 'let \[rson, op, lson\] = node.fathered;' on account of 3 \* 2 being stored in the order 2 \* 3 in fathered

## Day Twelve

*2017-04-01* · https://www.patreon.com/serprex/posts/day-twelve-8646752

https://github.com/serprex/luwa/commit/378d08d399b04f77043ba03baaca98d263382b58b8b814edbe2d42d6c2373ddf

Huge weight off my chest

shunt should probably push directly to the bytecode rather than be a generator

woo

## Day Thirteen

*2017-04-02* · https://www.patreon.com/serprex/posts/day-thirteen-8660532

Decided to work out multiple valued returns

Which meant learning how those work

So, as code:

function f() return 7, 6 end

local a, b, c, d = 5, f()

{4, 3, f()}

return 5, 6, f()

Also ... produces multiple values

Idea: multiple returns should be consumed once produced before executing more bytecode

So {f()} needs to be MAKE\_TABLE, LOAD f, APPEND\_CALL 0

Similarly introduce RETURN\_CALL. Then add VARG variants APPEND\_VARG, CALL\_VARG, RETURN\_VARG, LOAD\_VARG

So little point here: LOAD\_VARG needs to take a parameter as to how many values it will return. So a, b = ... produces LOAD\_VARG 2, STORE a, STORE b

The issue is that you can have f(1, f()) which means we need an opcode that pipes its multiple return into a function call. So I decided to create CALL\_CALL & friends

An hour later I thought about f(f(f())). CALL\_CALL\_CALL? This caused me to deeply consider allowing multiple return values to exist on the stack for a bit, introducing a LOAD\_MULTI\_SENTINEL to delimit their stack space

I ended up deciding I'd rather have a few variable length instructions. So now CALL & friends take a parameter which states how many chained calls they produce

Currently in the middle of implementing codegen for this

## Day Fourteen

*2017-04-03* · https://www.patreon.com/serprex/posts/day-fourteen-8672471

[Pretty quickly implemented multivalue stuff before evening.](https://github.com/serprex/luwa/commit/22ed79c82668b1ea0c27e6393218b20cd2d8c3be1af6033f4ed06aa1aa0caf5f)  Getting a pretty clear picture of how stack gets passed around, reviewed Lua's coroutine docs, have a clear idea how that'll work out with the current implementation. Decided to try work out something with simple for loops since they seemed simple, came across how for variables are implicitly scoped to the for loop. Going to have to get back to that since I only really thought about special casing block scope rules for repeat-until including until's expression. Of course multivalue is well coupled to functions so began getting that, got it as far as

x = 2

function f() return x end

return f()

Outputting '2'. Started skimming over thoughts on how to best implement parameters, caller needs to either pass a stack offset to where to start reading locals in from or else caller has to setup locals array & dump rest into ... or the aether

Of course that means the bytecode will need a concept of locals, in which case I should implement locals, but at that point I should implement block scoping, & while I'm in there I should figure out how to have upvals without having a closure keep the entire stack frame around. This is all mostly still being pieced together in my head, which shows by the fact that the [latest commit on the topic](https://github.com/serprex/luwa/commit/ab6acbc7af2947b27647bed3715f0ef76e54575a15f764149b8b5e130d78d386) adds a lot of code, rewrites little, & doesn't really accomplish anything. Also in that puzzle is \_ENV, which I've determined shouldn't need an opcode so much as desugaring. I was thinking there was some magic when in the REPL I found

\> \_ENV

{table}

\> \_G.\_ENV

nil

\> \_G.\_ENV = 3

\> \_ENV

{table}

But it all makes sense now: \_ENV is block scoped to the REPL. So I really can desugar unbound variable accesses to seeking \_ENV from whichever local variable slot scoping assigns it, 'LOAD\_LOCAL envid LOAD\_STR ident LOAD\_INDEX' rather than 'LOAD\_LOCAL identid'. The only challenge is figuring out how to create implicit local declarations, but I can probably get away putting that in the top level parse function

## Day Fifteen

*2017-04-04* · https://www.patreon.com/serprex/posts/day-fifteen-8686818

Sketched out how I want to implement scoping this morning. Have started working out how to translate from paper to code

Cases:

local x,x = 3,4 return x -\> 4

I generate code as

LOAD 3, LOAD 4, STORE x, STORE x

So going to have to implement subscope renaming to make the 2nd store essentially get shadowed out

Of course if this was all about local renaming that'd be possible to implement in the codegen pass. It's also important to maintain uniqueness given

local x = 1 function f1() x =  x + 1 print(x) end local x = 10 function f2() x = x + 1 print(x) end function f3() x = x + 2 print(x) end f1() f2() f1() f3() f2() f3() -\> 2, 11, 3, 13, 14, 16

& the issue in codgen is that given 'local x = 2 x = x + 2 function f() x = x + 2 end' requires the earlier stuff to know that f is going to capture that variable. So originally I was thinking of gathering any locals referenced in closures into context arrays & then having those be bound together with linked lists. Then LOAD\_DEREF can take 2 args: how many scopes up, variable id. But then I figured no need to make deeply nested scopes introduce overhead, store references to each context. This also means that 'function f1(x) (function f2() x = x + 1 return function f3() return x end end)()  end' will allow f2 to be garbage collected. But then I thought about it & decided why go through all this scope counting, since this is pretty static, instead upvals should exist in isolation, so... 'function f1(b, x, y) function f1() return x end function f2() return y end if b return f1 else return f2 end' the closures of f1 & f2 will reference x & y directly, allowing that x or y be collected independently

So the idea I'm settling on is to trace the AST twice: once with scopeX visitors & again with genX visitors. scopeX will generate some array of scopes which genX will id their scopes as they go through to know how to index. Essentially

(f f1 (f2 f3) (f4 f5)) while the stack during visiting has a history of 

f, f f1, f f2, f f2 f3, f f4, f f4 f5

A complete history can be kept more or less losslessly by having any scope pop push into the array, so f f1 f3 f2 f5 f4. This doesn't contain the nesting information but that'll be recovered by the 2nd pass since it'll be iterating in the exact same order. I should probably abstract the visiting logic to insure that but I'd rather see how it develops

That push-to-array-on-pop stuff looks wrong, might be best to push-to-array-on-push, giving f, f1, f2, f3, f4, f5. This way the order is determined by pushes, which we know are active, as opposed to pops, which occurs at the moment we no longer really care about that scope.. switched it for now

I've also updated the lexer to always have \_ENV with stringId 0. When a scope reachs the end, it's going to have to get itself to generate as LOAD\_IDENT '\_ENV' LOAD\_STR real-ident LOAD\_INDEX & similarly for store. Note that LOAD\_IDENT is a pseudoop; it's LOAD\_LOCAL when the variable isn't free & LOAD\_DEREF when the variable is free. 'free variable' being a variable who's captured by a closure

This adds having Assembler now take a parent. In reality what I've described is handled by each Assembler doing various scope stack juggling & falling back on getting its parent to try scope stack juggle when it runs into an identifier it doesn't have scoped. Whichever parent gets it marks that variable as being free & returns some free variable id to the child. Falling back on \_ENV when the root fails to match

## Day Sixteen

*2017-04-05* · https://www.patreon.com/serprex/posts/day-sixteen-8699705

Spent the evening drinking in the corner of a networking event

## Day Seventeen

*2017-04-06* · https://www.patreon.com/serprex/posts/day-seventeen-8713964

[+388 -106, this is getting messy.](https://github.com/serprex/luwa/commit/8a966d4638b77b76604483c6e8214bec51ea69a9bf3fabe32344df4afd15bdc8)  I dropped the idea last night of trying to have codegen retrace the steps of the scope pass. Instead any given invocation of a variable will be tied to a specific token index, & any given token index has only one interpretation of whether it is local/global/nonlocal. Key of the concept is all in the getScope/nameScope functions, the rest is all trace logic & block scoping. Moved subfunction compilation to occur within scoping phase, tho that's commented until I get around to it. Getting busy with a work project so that'll hamper this project

getScope's designed to have any upvar also mark the variable as being upvar'd by the between functions. This is because 'function f1(x) function f2() return function f3() return x end end return f2 end' needs g = f1(5) h = f1(8) to be able to pass the upvar ref to f3 on any arbitrary call to g or h

As an aside it turns out Functiondef was a totally useless rule to have so I killed it. I'd like to clean up the grammar code a bit, stuff like Namelist doesn't need to propagate to the AST

## Day Eighteen

*2017-04-07* · https://www.patreon.com/serprex/posts/day-eighteen-8726935

Time was short since I worked 10½ hours today, but was pleased with results. [Changes were more precise today.](https://github.com/serprex/luwa/commit/dd659b4f6ddc8a71ac15a7f694ff7a676317a84493d6afd4953956899f600481)  Got codegen of scoping working, then set to work getting this to run:

x = 2

local x = 4

function f() return x end

x = 6

return f()

This was suppose to use all the variable access methods but it actually skips out on LOAD\_LOCAL/STORE\_LOCAL. Oh well those ones are trivial. Got pretty stuck on LOAD\_INDEX's broken opcode definition (& was generating with undefined arg afterwards to boot)

Infinite recursion was ran into with getScope, ended up splitting up logic & landing on that nice locals\[0\]\[0\] shortcut

Of course the puzzle of the whole thing was free variables. Have to remap local variable IDs to free IDs which I then map which free IDs get put into a child function's other free IDs in order to have the upvals flow down the call chain

With switching to a Func object rather than reusing Assembler, I needed to add in idgen to avoid using Assembler objects as map keys

Bonus elegance: no more \_G in vm. Bonus semantic check: Detect invalid use of ...

## Day Nineteen

*2017-04-08* · https://www.patreon.com/serprex/posts/day-nineteen-8739422

Since function scoping seems to be working, [it only made sense that I should start on function calling this morning.](https://github.com/serprex/luwa/commit/0f1ddd1501b59d850c4e0ea8b8dcec75f07eae390e5ca649a922c912cc1232ec) Which meant getting parameters into locals/frees. Lots of diffnoise from deciding to keep the stack out of the context. Had to change run to have vm be a paramter so that vm can be changed during call for tail calls

[Evening](https://github.com/serprex/luwa/commit/9659affc65a604ba1c5e5b3d3d2554bd0dbd254ad0bc04429c00a626d73361bf) was spent getting function calls further worked out, getting stdlib started on now that an ABI of sorts is known. Also needing to get scoping tested, as it currently fails to scope mandelbrot renderer. But things are getting close to having mandel rendering: print works

## Day Twenty

*2017-04-08* · https://www.patreon.com/serprex/posts/day-twenty-8749215

One of those days where I can't focus, & that'll only be more true in an hour

[How I skipped for/if/for](https://github.com/serprex/luwa/commit/b0979d523c71210451e3486aad5f081f23a6f34f2583128bf1e9c6e0b7c3b29e)

[Aliased call chains' produced values with their requested output, whoops](https://github.com/serprex/luwa/commit/4dd0e2057b73405bc06c375730053b3a56b4d80516a08c6be77c65f4a4cdfb11) 

[Perhaps a readme will make this project accessible](https://github.com/serprex/luwa/commit/660cbc155065b638f72262e4f72cb62bef8826604fc259b0fe3bf15a066a4d77)

[Passed up fixing codegen of for loops when implementing their scoping](https://github.com/serprex/luwa/commit/25268d4bbd821f2b6a6d669cc8a32b015f5ba897b4ea5214dbbe1032f02d391e) 

[Ye ol math](https://github.com/serprex/luwa/commit/f936a747c0c8b03288521f3e75465d1c7e58b0f8b84ce6972595d485e3028557)

[Both pair & ipair; only ipair works](https://github.com/serprex/luwa/commit/ebab53215d438086d84cf5b8d5056ca48d268d53cf3bce8518d89fe391bc13d6)

[Definition issues in for loops, missed endval refactor & more on APPEND logic](https://github.com/serprex/luwa/commit/361bf78e8523e2a761f781ad90bf60e47e37cf0dd1f6a20366eb9abf68e263bb)

[Again I missed the endval refactor, this time for RETURN logic](https://github.com/serprex/luwa/commit/ac3a2f06f2d74abf56fc9f407412ecab87a7e74b9101bba8156a97f03895d3db)

Yelling out from this pit within pits within

## Day Twenty One

*2017-04-10* · https://www.patreon.com/serprex/posts/day-twenty-one-8763117

Felt like making two-line commits today

[Fleshing out env](https://github.com/serprex/luwa/commit/987d1eba1e2b0a4d9e444d42f0ab9d17000788632911e4414e654ff0eda2947a)

[Nitpicking readme](https://github.com/serprex/luwa/commit/ce948a7d77c95bc8282ab579df5994667656c51719152f1435d4e5962462c72f)

[RETURN\_VARG, APPEND\_VARG, pushing for generic-for,](https://github.com/serprex/luwa/commit/c30aa0b7795418e18eee554be616c57d3faf48cb5ce06afcf904b335fd7b110e)  turns out I was failing hard on codegen there & was getting pc to become NaN. Also found out that I'm not so sure about how to do coroutines. Not currently storing the callstack, vm isn't reentrant, will have to figure out some ABI with the return value of functions. & log/log10

[Remove LABEL instruction.](https://github.com/serprex/luwa/commit/ddeaa1fb03257e028f43db8bebe03fe20dbec13f5875e3d6d09cbd8ba486ec1e) 3 words explain so much that was going wrong there, was pretty straight forward, I procrastinated on that too long

Experiment: looked like [Fieldlist could be inlined](https://github.com/serprex/luwa/commit/a8638091e10239e1d1760b621d96e1ec62994cfd8a8ebeae72a242700a67d0c4)  to flatten the AST a bit. Soon followed with [Explist/Namelist/Varlist](https://github.com/serprex/luwa/commit/dd8a2ca4e18a55a2a74060750f2163795f23605fa42ad3c055836707c1117601). I had to stash/pop that change as the initial take caused weird regressions, all sorted out tho, wasn't getting fields from parlist, instead selecting off node

[Got through nested calls.](https://github.com/serprex/luwa/commit/814281b6b220d511fd309cefb826e482a9d682d56375214b44e319c1af0e3641)  I procrastinated on that front for awhile since I wanted to try avoid duplicating code. I ended up copying/pasting quite a bit

[Forgot to 'git add thread.js'](https://github.com/serprex/luwa/commit/044cf516b03d2649047dee6c8b598847cdc1e2d6155d946bbe389d5ed56e7481)

Played around in the REPL to figure out STORE\_METH semantics. Turns out 'function f:a() end' is equivalent to 'function f.a(self) end' so added self to always being in the lex table & implemented that sugar. Upside: [STORE\_METH is not an opcode](https://github.com/serprex/luwa/commit/c8b73530c15b37fed6f0d208ddfaf7881702ef8c2dd77cedd8fda6f5e0172c95)

Back to flattening the AST, [removed Parlist & Fieldsep](https://github.com/serprex/luwa/commit/6603eb389f5538c4fc2e5c7dece7d317a371923aaa344a7d3e6cb9156bc0cecf). This required creating an of which doesn't track which variant it resolves into. Kind of neat how the syntactic distinction exists where there's no semantic difference. Guess that happens with most sugar, this is just a very primitive sugar, being able to say {1;2} instead of {1,2}

[tonumber, tostring, pairs](https://github.com/serprex/luwa/commit/27f4990bfeace819bd6a3fca20de6c8ff051c55ea240da5fa960be9d9fb2f3b2). tostring is my first take on interacting with metamethods. I'm a bit tempted to move the metatable reference into the Table object. The keyidx/keys/rm fields are pretty cringeworthy. I've some thoughts on lazilly initializing those fields, maybe even having the heavy lifting delayed until next is next called

## Day Twenty Two

*2017-04-11* · https://www.patreon.com/serprex/posts/day-twenty-two-8776504

Got some refactoring out of the way to try move towards default modules being their own cjs modules. This made it easy to then hook up getmetatable to return {\_\_index=require("./string")} in order to let ("asdf"):len() to work out. [So now \_\_index is implemented](https://github.com/serprex/luwa/commit/47ae0bc6cbce86a27f161cb6a992713903d5cf0a96ade84c0b82715c7240530f)

Finally decided to dig into why mandel was causing unbound growth of stack while infinitely looping. Issue was that for-loops keep their intermediate values on the stack for the duration of the loop, so break was skipping FOR2/FOR3/FOR\_NEXT popping those values off when loop was over. This required adding some depth tracking to Assembler, made POP take a parameter to keep the size constant, could still avoid generating POPs as I currently do for break-inside-while-inside-for

Then nested calls weren't working which I flip flopped between a few different ways around these off-by-one/wrong-direction bugs, ended up coming out with it fixed, resulted in dropping parameter count of call functions, no longer have any 3-parameter instructions as a result. [Meanwhile continued on stdlib while that refactoring was going on](https://github.com/serprex/luwa/commit/d67dc48ef9c3a587e34ddaaf5f4488f4a6ea90dcbd0764704e5a1827f2e14ffb) 

## Day Twenty Three

*2017-04-12* · https://www.patreon.com/serprex/posts/day-twenty-three-8790398

Fix typo in parsing [local function f()](https://github.com/serprex/luwa/commit/e75da9f1face9e868432979037d4cb80600227e05ce795688864b696cba7ef4e)

Coroutines work. Decided to continue abusing javascript generators & instead of having some mechanism where functions return null on success & an array to store a callstack which stores enough information so to return tho whichever spot in the code was calling on success, I just made coroutine\_yield be implemented as '[yield](https://github.com/serprex/luwa/commit/e75da9f1face9e868432979037d4cb80600227e05ce795688864b696cba7ef4e#diff-5825dc4c5082751b8301bec50a02bc0dR499)' yep had to link to that commit twice. Fun bit: turns out we don't need to pass the caller in the ABI

So whenever JS engines get around to optimizing generators this'll prove a wise choice. Until then w/e w/e, I do what I want

## Day Twenty Four

*2017-04-13* · https://www.patreon.com/serprex/posts/day-twenty-four-8802596

Rose at 0430. [Continued fleshing out coroutines](https://github.com/serprex/luwa/commit/3725bcf471aa6b1bc16d94a12213f038d740d528a6c56a28852aaa80a7f33c60). Reviewing string api, reviewing patterns. [Wrote a repl](https://github.com/serprex/luwa/commit/bf7b1d6200812af9e5ee3ff3fa93240e4bc9d949b5f52e805143113172f22dd7). try-catch is because immediate readline call was causing EAGAIN. [Fixed string escapes to be decimal, not octal](https://github.com/serprex/luwa/commit/928c9fcb81634ead2c95885421cf443a3f4158565147807b63c5627c847d5472). Noticed this misunderstanding on my part while reading about string.pack. [String.reverse](https://github.com/serprex/luwa/commit/1204c7f55dcb9eb4200113b6c4b382413818290454b80ba47cffbb4538caded4) & ran into issues while trying to call string functions so fixed. Went after that one since it looked obvious enough, don't know how I missed it first time around. Referenced jsperf for string reverse. I reference jsperf quite a bit. Hence not using Number.isNan. [I'd been getting annoyed seeing print output always being an array](https://github.com/serprex/luwa/commit/1d55e5388b3880de8bf5ec2a16225748e8476318f39703d698e47fc4ba54c7d9)

At this point my mind was fluttering, no thought could persist without forming a mantra, So sought rest. Realized that I'm going to have to drop using string & use Uint8Array as my string type. It'll be easier for wasm port, so that's a plus. Slowly going to start implementing objects to be wrappers around indices into a WebAssembly.Memory buffer

Then I found out that 'a=\[1,2,3\];delete a\[2\]' results in a.length still being 3, not 2. So figuratively rolled up my sleeves & [reworked Table](https://github.com/serprex/luwa/commit/c9c2b81437128fdba3fcf3969d6c4272b572d9d867bbbfe0ef035c311480fab6) to now exist completely in the hash Map, tracking borders in a sorted array & deciding to raze any code which wasn't trivial to switch from fiddling with the array field. Turns out scopeVar was broken in calling scopeIndex. Trying to input table test cases into the REPL & getting syntaxes errors, joy. Got cute with appendix both in name & mixing postfix/prefix increment. Append opcodes now all take an index at which to start appending values

Fragment of mutter, don't know where to stash these things: A table is a map, a mapping, not a map, but a mathematical map.. at least imagine a table, not a table

Oh I get it, it's been an hour, now it all makes sense it makes sense

## Day Twenty Five

*2017-04-14* · https://www.patreon.com/serprex/posts/day-twenty-five-8815549

Quiet day[...](https://github.com/serprex/luwa/commit/56130ecf7d5ae946a6c75978f4c2215b312fcb429327029e06506878d60311fa)

[Metamethods are inherently tied to the stack machine](https://github.com/serprex/luwa/commit/5610d215e8e3189af4e24f7118d7583fefbfd08b5b6aa246556d0b47c189df8f). This seems like a problem, essentially making that I can't create a generic 'add two lua objects' function that doesn't devolve into creating an intermediate stack to run metamethods on. So I'm going to set this thought down & focus on the WASM goals. I've been trying to decide whether to write in the S-expr wast of binaryen, the stack code as shown by Chrome's debugger, or to begin on writing my own Forth. Clearly I'm procrastinating as a process of convincing myself of the last option. But maybe that's wrong & I should go after something like how the Mill's assembler is C++ which happens to output the binary machine code. Bleh, too much pondering, not enough empirical input to make a decision, can't let that persist

## Day Twenty Six

*2017-04-17* · https://www.patreon.com/serprex/posts/day-twenty-six-8850794

Belated post. [2 microoptimizations](https://github.com/serprex/luwa/commit/1b0fc2b87c59b26969eeea072e1d70e42ecd96e90afc7833e89ee50afc438b1b). It then struck me how to implement some minor form of tracing into WASM codegen without first having to do the hard work of implementing Lua datastuctures in terms of offsets into WebAssembly.Memory: trace in this JS interpreter, if code is entirely numerical generate WASM for that. This seems like a good prototype step

The matter becomes representation. A traceset should follow the stack's types, splitting when types differ, & then joining back together when values are being popped. ie a DAG

I was going to flesh out how to implement this today, but instead [I read Gulliver's Travels](https://www.goodreads.com/review/show/1973626981)

## Day Twenty Eight

*2017-04-18* · https://www.patreon.com/serprex/posts/day-twenty-eight-8865099

Counting days by twos has days happening too fast

[Did some renaming to match Lua's metamethod naming convention more](https://github.com/serprex/luwa/commit/7644f6e39842219370db9bbd3d3f63fb2fdb5c483e1dd866552266d928bc9739) , decided to trim opcode space in favor of outputting more ops, includes refactoring to store metatable reference in Table object, & making callObj a tail call. Little bug in this commit that'll get fixed in one of the following commits. I'm going to vomit them all since they're mostly me poking around trying to get things working nicely on [travis-ci](https://travis-ci.org/serprex/luwa) & [npm](https://www.npmjs.com/package/luwa):

https://github.com/serprex/luwa/commit/99afe9ca515663c3145596ee9d124b63d8da5e1ac0898918942b4b8e26fa6aa3

https://github.com/serprex/luwa/commit/66f6b12763de1f2bf0ac28cdc1731df92ebfa74c0e9fd3c804bff8ba1018988f

https://github.com/serprex/luwa/commit/4494dc5abdcf91a62407dab28ed4c69555e67aae32bd6e91972a0f933d3a0a3e

https://github.com/serprex/luwa/commit/1c95fff31ecb01dc52a3d487dfa2e645d106dfef3a12d221f77937bf9cd20b1b

https://github.com/serprex/luwa/commit/4e288d8e1df7a83fd683c39be7584ba64491a2becf3aae3745920bcb8bbfc325

https://github.com/serprex/luwa/commit/a0a4418963b2fc09a2f9cb9c9789ea52401bf7815665fe3533fc292181c75cce

[& fix NaN regression](https://github.com/serprex/luwa/commit/09daedea955797b99328c774c3ec47566041a4315cf1e3891bb0e56b2f1498fd). [Finally checking in trace.js](https://github.com/serprex/luwa/commit/6315e0bfdc537617b196021e6301b4a9caf02be3c1ed7bf7e2c4347a6f3a6292). Bit late so didn't do the hard word of actually fully integrating it into the bytecode VM. & while the API seems about what I want, it fails to properly encode itself: pops don't collapse together once their stacks' types match. Yesterday I mentioned it being a DAG, that only goes for basic blocks, it's a graph of DAGs, which is kind of mincing words. Going to want to persist the set of indices which are labels in order to encode forks at points where control flow by barge in. Basically

if (b) goto a

\[asdf\]

a: \[stuff\]

..should be transformed into

if (b) goto a

\[asdf\]

goto a

a: \[stuff\]

Except without actually putting it into the bytecode. Somewhat tempting to break up the bytecode into an actual array of basic blocks, tossing around in my head how things are going to compile & how i'll probably be doing a loop-switch with basic blocks. Having to wonder whether it makes sense to have the IR be SSA & convert SSA back to stack code when compiling. Hoping to stay stack oriented the whole way

## Day Twenty Nine

*2017-04-19* · https://www.patreon.com/serprex/posts/day-twenty-nine-8877763

[I lied](https://github.com/serprex/luwa/commit/f345916037ff75a472f460295ce5ece6d2f4dd763ccf32c6806210d72627f05a)

Decided that this whole TraceSet -\> TraceBlock -\> TracePop -\> TracePush hierarchy was too much. Instead of focusing on nodes I switched the focus to edges, where an edge is defined by 2 nodes & a count. A node is referred to as an "id" because they represent a code offset alongside the type info at that point (push/pop). I filled in most of the remaining opcodes' trace code

Did quite a bit of skimming over trace jit literature today. Mostly too abstract. At least I got to reread [this classic](http://article.gmane.org/gmane.comp.lang.lua.general/58908)

SO anyways, returns aren't being traced properly. I either need to start caching contexts based on function id & swapping out traces (but with some kind of interprocedural edge?) or I need to have bytecode exist as a giant chunk which gets into dynamically linking new code so then offsets are position independent

Of course this means I've thrown out the whole basic block thing out the window. Traces don't care about your flow control; that's for the trace compiler to worry about. That mythological beast that has yet to manifest here

Also thinking of unifying the code paths for func/jsfunc by creating a set of 'real mode' bytecodes which I can then use to encode the stdlib in as bytecode. This would also want to create opcodes for stuff like coroutine methods & metatable tinkering & string util & table util. So clearly that's a slippery slope that I'll take care to sidestep for now. Focus is to get tracing to a point that it can detect a hotpath of numerical code & generate a little wasm stub which'll have more overhead being called into then it'll save since it'll only JIT like an opcode or something

## Day Thirty Four

*2017-04-24* · https://www.patreon.com/serprex/posts/day-thirty-four-9147007

[Got distracted](https://www.codewars.com/users/serprex)

Also busy doing stuff. Trying to sketch out how to trace the call stack. [I did the preliminary stuff](https://github.com/serprex/luwa/commit/5c0cf01f872e2f1127bd153925c7b3455a1d0cedba3c36dfba5b33258559c95e). Thinking of making context be part of Id. Then cursor can trace through calls. Right now cursors are somewhat per-context. Part of me wants to ignore that and just get a basic script working like

i = 0 while i \< 10000 do i = i + 1 end

Which might be a good pick-me-up milestone-thing goal

## Day Thirty Eight

*2017-04-28* · https://www.patreon.com/serprex/posts/day-thirty-eight-9414204

Busy week at work

Been getting some code written up during morning

Need to track labels in order to put together basic blocks. Did that this evening

Codegen right now is being written assuming ints, guards will have to come later, the loop is pretty straight forward so only having to setup tracing logic for less than a dozen opcodes

LOAD\_NUM 0, STORE\_LOCAL 1, $l, LOAD\_LOCAL 1, LOAD\_NUM 1, BIN\_LT, JIF\_NOT $e, LOAD\_LOCAL 1, LOAD\_NUM 2, BIN\_ADD, STORE\_LOCAL 1, GOTO $l, $e, RETURN

Where RETURN can exercise jitcode-to-bytecode fallback

Key right now is to sit down & rework my Befunge jit logic to this. But not today

## Day Forty

*2017-05-01* · https://www.patreon.com/serprex/posts/day-forty-9626311

Time to pivot. I wrote up a [jit.js](https://github.com/serprex/luwa/commit/605c7e1f32b4329384036ee481dd1b3f7ad2dae340018cb037040252d8ce959c) which starts on trying to generate a non zero amount of wasm which is massively incomplete & incorrect. I've also started on a meta language to write the wasm runtime in. I'm realizing how much I need to shed the javascript ties. I've talked before about writing the objects to be implemented in terms of a pointer into a Memory blob. I could try to gradually transition like that.. or I could start anew

So I took to benchmarking [LuaDate](https://github.com/LuaDist/luadate) to guide some changes to the lexer. Specifically [merging the sn/ss mappings into a Map](https://github.com/serprex/luwa/commit/9f3dd18ae1d2c2910ac7a0c7fda03ff5e94a84ac7830ef58aa40cdebbf0fce02) & [compressing it into a Uint8Array](https://github.com/serprex/luwa/commit/591abc6c01047dc53e0fc4db762766c9c708fa8910fd9f2fe90587e62926d6ea) where \_string/\_ident/\_number are variable width tokens. Also [making sure the token stream can be garbage collected](https://github.com/serprex/luwa/commit/1ecfc073d0a1de08d60bab59697fd306c825ce814427f781575a6deecd25cfe1). Cue [regressions](https://github.com/serprex/luwa/commit/02cb876db4e55720d622193d83a5d0b030a6d5463e8fb9c3d8f8d302b4f749d1) & [last minute refactoring](https://github.com/serprex/luwa/commit/8d28468c530acf423941746ac4ee00251b136dd266227616b418a568f80de01d)

So next step is replacing ast.js/bc.js with a wasm implementation. I'm considering if I suck it up & use C/emscripten for this. Nahhh

## Day Forty Two

*2017-05-04* · https://www.patreon.com/serprex/posts/day-forty-two-10183020

 Since I'm jacking out for the next four days I decided to post about this wip wasm work which is currently at the level of [electric doodles](https://github.com/serprex/luwa/commit/d2a06fad7fa9ec8efb986142616063363cfc54ed74640424688d1097c21a9af2)

I have a sketched mod of mkcjs in *scripts/mkwasm.js* whose purpose is to compile whatever dialect I settle on for writing wasm into an actual wasm module. Going to need to come up with exporting to a javascript require-js which'll be the entry point

Of course before I write an assembler I'll be needing to settle on wasm. So *rt/* is acting as a directory for writing up the runtime. Currently trying to poke at how to implement tables as a basic hash table in raw wasm seems like a good starting problem (also I've never written my own hashtable before so time to get wet), but that's quite unrelated to the deliverable of getting the parser implemented in wasm. On that end there's alloc.wasm which is going to act as interface to grow\_memory for managing the heap. I'm intending to go with reference counting over implementing a gc for now since there's the [GC feature proposal](https://github.com/WebAssembly/design/blob/master/GC.md) which I figure I should wait on

## Day Forty Seven

*2017-05-09* · https://www.patreon.com/serprex/posts/day-forty-seven-10746509

[Still in this wip mess](https://github.com/serprex/luwa/commit/68f7795866a371cdfad3f067e6ef2052032f773a9a5c010da0b3702b1a561e85)

Copied out ops, included some aliases, going to need to encode type signature of instruction, might decide to drop aread32/aread16 aliases for some other mechanism

## Day Forty Eight

*2017-05-10* · https://www.patreon.com/serprex/posts/day-forty-eight-11023180

Considered conceding to wast à la [wasm-games-by-hand](https://github.com/abagames/wasm-game-by-hand/blob/master/src/game.wat), considered rewriting everything to follow a lexer/parser/compiler chain similar to luwa's JS implementation, but kept too, futher deferring name-to-number binding, focusing on [generating what bytecode I can](https://github.com/serprex/luwa/commit/8ddd57ca4ac48593a4e7d44df98d3181ae45426e9669b677badf2c3794ad50ed) in order to get an idea of how I'm going to generate the module as a whole

## Day Forty Nine

*2017-05-11* · https://www.patreon.com/serprex/posts/day-forty-nine-11124503

Been tossing around the idea of implementing this wasm assembler stuff as a guile script, try tap into that for macros, was pretty lost, decided I'd rather port to that than pivot, deal with the hard things with what I've got, so kept on there, going between implementing specific handlers & wanting to implement a similar parser combinator method of parsing lines. It'd be implemented in such a way that the lexer is just line.split(/\\s+/) with tokens being strings. Going to let this series of hacks continue while I think of how I'll rewrite it after. Kind of nice being able to know that a rewrite will happen, too use to 'rewrite it after' being 'it'll never get rewritten', thus forcing 'rewrite it now, before it's too late' development

## Day Fifty

*2017-05-12* · https://www.patreon.com/serprex/posts/day-fifty-11138380

[Getting there](https://github.com/serprex/luwa/commit/493a401b05baaa51af021003fb41e34dc49eea7fc2e36716184650c5fae57c06). [Made a commit before getting compilation working in fear that I'd overwrite some key file by accident](https://github.com/serprex/luwa/commit/67d944078ecf873fa6d0fb55098f580d22f298f027b5d11e2561b176cdc95785). Been in a hazy state for programming as of late, thinking through insurance processing, the solutions are going through me as a piling on of code that'll hopefully spit out the right answer, rather than mapping it to a graph of data flow, modular, pieces small enough to roll around with the tip of my index finger, only to drop them back into the soupy mess of text which they've been encoded within

Output of std.wawa is off due to lack of implicit parameters. Going to do the polish work of implicit params & maybe get into type inference after that (ie 'add' should resolve to the correct add instruction. Realizing now that I'm not sure if i32.add can consume 64 bit values, or mixed type values.. that would explain why the explicit opcodes rather than making instructions polymorphic, as the type prefix is really specifying only the output of the instruction in that case.. may have to experiment)

Somewhat tempted to clean up std.wawa to have it compile properly, falling back on wagu (wasm-guile) as the savior beacon from this assembly twiddling dev environment

## Day Fifty One

*2017-05-13* · https://www.patreon.com/serprex/posts/day-fifty-one-11155675

[Got it to the WASM validator's door](https://github.com/serprex/luwa/commit/8c068b8ba1f69b7c6d7f2834d477ad6bb5e0ad8fe6923f98d250918cf707457e). Noticed tests were failing by the little red exs in commits, [so fixed](https://github.com/serprex/luwa/commit/302ba0e582347f3fd97216a901f56a44868bb32085dbd8e4d86f19f8ab731c68). Afterwards I got back to trying to [simultaenously get further with valid wasm whilst shoving even more invalid wasm in](https://github.com/serprex/luwa/commit/ece5c983a8c88f57889c823417ff3e5e74147eda99f476fa20feb8f067d20edd)

## Day Fifty Two

*2017-05-14* · https://www.patreon.com/serprex/posts/day-fifty-two-11172641

[Thought out how to do immediate encoding](https://github.com/serprex/luwa/commit/13118da1ffb2424cb8e7c9959c45fa8ca0db50229902315f491df7513b070c62)

## Day Fifty Three

*2017-05-15* · https://www.patreon.com/serprex/posts/day-fifty-three-11202310

Got [std.wawa to validate](https://github.com/serprex/luwa/commit/59b40ffb36f6a59a9eb4cb36b9bb8b1e418c8eaf06fb3d5b9c202ecbb05e256a). Then the [whole bundle](https://github.com/serprex/luwa/commit/c36836262d7278fc78f9d7fb7f9c8b14765dfc5defd55a2016ef9652e851547c). Turned attention to [hashtable building blocks](https://github.com/serprex/luwa/commit/476c083ffcfd57cc9dc59e13b6831cf65ac6415c824d6af4accc7cedfafb942f)

I've never had to really consider how to create a manageable assembly application. Especially with some of the decisions I'm making where I'll have to learn how to refactor this kind of thing. Probably'll be a lot easier once I convert over to making guile be the macro assembler

I didn't know the ABI of grow\_memory at all. Going to want to rework malloc to batch the grow\_memory request to a single execution

## Day Fifty Four

*2017-05-16* · https://www.patreon.com/serprex/posts/day-fifty-four-11219823

Doing something really helps understand it. I've always been a little confused by linear probing & it's ilk, but now it's all so clear. Because I wrote [tabget](https://github.com/serprex/luwa/commit/3c0cb27e07542af5ad1248f6ce8634da25d1f249b98de72bbb36228e521dd3ac). Well, I'm still a bit confused: If I insert A into 3, then probesert B into 4, then delete A, now B is unreachable.. I guess that's what tombstones are all about

Currently I'm pulling a PHP & having hash(str) == strlen(str). I'll get to that when I actually get to string stuff. Still need to write tabset

Bug: tabget doesn't wrap around, instead returning nil if it reaches the end. Will rectify that tomorrow

## Day Fifty Five

*2017-05-17* · https://www.patreon.com/serprex/posts/day-fifty-five-11233549

In a haze of hashtables 101, [working out tabset](https://github.com/serprex/luwa/commit/a2a6126101d0f1ca5708e88529e7888bd679a7a999c4956b441d50645f7b26f4) , which happens to be tabdel since I'm implementing Lua's semantics in the primitives, need to sketch out the refcounting story, will look into breaking up tabset tomorrow so that I can reuse the logic for when the backing array is not inside the struct. Or maybe I should setup the loop that struct's length is set to 0, proceed to call tabset while iterating old backing array, which is no longer referenced by struct.. yeah that seems about right

## Day Fifty Six

*2017-05-18* · https://www.patreon.com/serprex/posts/day-fifty-six-11248042

[Going to have to get around to testing this stuff eventually](https://github.com/serprex/luwa/commit/d7c63212cbbf56f00598084781d3f296272a0738ff4a0f4915c282cb5e740c6f). mktable giving a good example of code that yearns to be macrocompressed

After I figure out how to test this hashtable I'll move on to implementing the lexer. Will have to decide whether it's going to use tables or some specialized hashtable (ie not carry around a nil metatable & an array component)

Should probably create a datastructure for resizable arrays. Mostly ticking off what's necessary to mostly port lex.js in a straight forward manner

## Day Fifty Seven

*2017-05-20* · https://www.patreon.com/serprex/posts/day-fifty-seven-11285809

Get it [validating again](https://github.com/serprex/luwa/commit/e5ec2d3f3dd4156387b6ea3c01cc7b9bb41f7c0798f644fa6532be28a1557ca9). Then get it [working](https://github.com/serprex/luwa/commit/0a403adde244179afdb3e64e3a000304e97699f1fe30d563bc4307a83856af9c). Have been able to test that t=mktable();\[tabget(t,5),tabset(t,5,5),tabget(t,5)\] == \[0, undefined, 5\], where 0 is nil & 5 is false

Issue: nil is currently being initialized at 0x0. So my use of 0 as an empty slot & nil as tombstone didn't work. Then I realized that I don't need explicit tombstones: don't clear key on assigning nil, allows reassigning nil'd slots, vacuum out nil values & nil keys on rehash. nil keys are now always unassigned

Bonus: [fix up malloc](https://github.com/serprex/luwa/commit/f9373c7366f3e0b1252e864e1228e719c17862dbaff3b8d4e1b2aeac804b4fb7)

## Day Fifty Eight

*2017-05-22* · https://www.patreon.com/serprex/posts/day-fifty-eight-11299990

I spent over an hour stuck because I didn't realize br 0 in a loop doesn't break out of the loop. Anyways I've decided to go with [the heap being 100% GC'd](https://github.com/serprex/luwa/commit/d3ec5e6e5c56d772603f81147ddf329de120f9f89e9966bb96638b8971f418e2). To start I've settled on making every allocation typed, this includes the internal buffers of tables. This'll apply to the callstack too. There's an oroot global now I haven't gotten to: it'll be a vec of roots. The GC will be compacting. Right now I'm thinking 2-state mark-and-sweep Lisp2 because I understand how to implement it off reading the description

Mark/Sweep bits will be stored in lower bits of relocation pointers. Going with all allocations being 8-byte aligned so that the GC's copying can assume it's safe to memcpy with 64bit instructions. No 'next' pointers because given an object one can deduce its size, so next is self+sizeof(self)

Had to jiggle with table code since I'm no longer storing capacity inside the table struct, as that's stored in the vec instance. vec initializes filled with nils, this way I don't have to store a len/cap pair in vecs. Code had to rethink a bit since various values were being stored as element count rather than byte count, but vec stores its size as byte code, even though it must be a multiple of 4, as vec represents a collection of objects, ended up mostly simplifying the code

## Day Fifty Nine

*2017-05-23* · https://www.patreon.com/serprex/posts/day-fifty-nine-11313088

[My first GC](https://github.com/serprex/luwa/commit/78d7dc7409185f2d609f6345ba4bc18fbcf6dc35b53074fe5b6a8f19ea0677f6). Will leave testing it for later. String's hash is some rotate/xor numbers I pulled out of my ass, code includes padding the end of a string's allocation with nuls in order to not have to bounds check. Unfortunately that's wrong since looking at it now I forgot about the 13 byte header. Will fix it up after posting this to have specialized code for first 3 bytes

*edit: **[done](https://github.com/serprex/luwa/commit/b636a574be0adcae22b5365e76c2360e680d7c74c26b0ea94142b0d451d66b88)*

## Day Sixty

*2017-05-24* · https://www.patreon.com/serprex/posts/day-sixty-11335964

Writing this with connection issues

Decided to finally experiment with breaking-to-end-of-function, found that it can act as another form of if, opens up potential with br\_table & br\_if, also means I should prune trailing rets in my code. Then was having an issue with loop fallthru. All this time I've avoided this behavior. Probably worked around it in debugging sessions. Documentation on webassembly.org was pretty sparse, clearest mentioning I could find was [this blog post](https://binji.github.io/2017/03/05/webassembly-type-checking.html). Some hinting with a '[remove bottom label](https://reviews.llvm.org/D25118) ' commit to llvm. I had previously ran into this when an attempt to break from a label acted as a continue, at the time I thought that meant br/br\_if/br\_table all jumped before the previous end, hence fallthru for blocks, continue for loops. Brings me back to finally learning in college that continue evaluates the condition when I had a do-while(0) with a continue to act as a reloop. Thought it was a Java idiosyncrasy at first. Anyways I got out of bed realizing [an error](https://github.com/serprex/luwa/commit/36c324dd3dc0b0751a3e617e61d42c399dd8118d2fe4f3e0f9f8f143265237c5) last night, had to fix it then because either I'd have trouble sleeping or I'd forget by today. Then back to [constant fixes](https://github.com/serprex/luwa/commit/d68851928ac6a0be9a7f87fa8a803d48769af84434b560c445b4538dd787af37) before getting to next on the list: [gc integration](https://github.com/serprex/luwa/commit/499b4bbd04b7ddbf3ccff975267175a2cfcc5d64028223b8c9ca03bb5bcedcec). Which then leads to this whole paragraph's start where I got into deeper debugging, thinking of making a test script in index.html, kind of waiting on node 8 to release with wasm1, found out the Firefox I'm using now exposes wasm debugger, was neat seeing it shows local values, still neither Chrome nor Firefox showing stack slots tho

## Day Sixty Four

*2017-05-28* · https://www.patreon.com/serprex/posts/day-sixty-four-11404965

[I feel like I should be writing a lex generator](https://github.com/serprex/luwa/commit/5030778317dc040b150c352ffd8c673d50e3c475b6b64ce688a2afc38287431e). But hand writing it is helping place me in a first person perspective of dealing with all pointers in local variables being invalidated by any allocations. So coming up with a stack to track objects. Will probably eventually involve into the callstack, but callstack has to be somewhat flexible given coroutines

## Day Sixty Five

*2017-05-29* · https://www.patreon.com/serprex/posts/day-sixty-five-11424007

[Two character operators](https://github.com/serprex/luwa/commit/43f6ace8130b1e15b768becdbba4298d3ebdf5be206edeb3bb070cf29efc0697). [In two parts](https://github.com/serprex/luwa/commit/907088622e362de296ce449d17af08924fd474623e6426ce1cf33cd23cb96368)

## Day Sixty Six

*2017-05-30* · https://www.patreon.com/serprex/posts/day-sixty-six-11449547

[Cleaned up 94 deep blocks with named scopes,](https://github.com/serprex/luwa/commit/bea7750e6a228fe74361ede90e7ca65c988b0b94826799e529dd3ad0fbaef832) helping to make managing depth straight forward. Also makes it clear that the only things the lexer really needs now are identifiers, strings, numbers, comments

Mostly distracted this evening running Act III with a javazon

## Day Sixty Seven

*2017-05-31* · https://www.patreon.com/serprex/posts/day-sixty-seven-11472785

Decided to start with the easiest of the remaining lexemes, [comments](https://github.com/serprex/luwa/commit/40f08da4426e1ce0dca7f06da8fe381b2c35369c9492475b00dfbdb3412f7d22). Spotted a bug with the js lexer's handing of -- at the end of a line. Didn't finish the logic as I still need to add the scan for multiline comments. Kinda sublime that multiline comments are also used for subline comments

## Day Sixty Eight

*2017-06-01* · https://www.patreon.com/serprex/posts/day-sixty-eight-11500154

Lex [dots](https://github.com/serprex/luwa/commit/6cf3936e4d2d0e2147c25084896418555f97b996dbebe000e64518ac593488df) & [comments](https://github.com/serprex/luwa/commit/a43605346fd696d2361adbdb26120c14ed8bf8a5002786301f6a67dada073889). Figuring on waiting for nodejs 8 to hit extra, should be able to then write up some CI to demonstrate how broken all this code is

In the meantime I'll navel gaze about WebAssembly & integrated GC

So effective GC should be precise. Feel like each object should be it's own miniheap. Or object we'll say. 'allocate X Y' returns an object of size X with Y object references. Default them to some 'null' value. One can then use obj.i32.load or obj.i32.store or obj.i32.load8\_u or etc which would take an additional 'object' off the stack & execute those instructions on the memory segment of it. Include an obj.load & obj.store to read the nth object. Include a load.nullobj instruction

Expansion is to include the ability to allocate a variable number of bytes or object slots. Also to have an instruction which'll read from the Nth object slot where N is some runtime value. This would facilitate having a vector of objects as opposed to having to create some cons cell soup

Important effect here is that we never expose the pointer locations of objects. & it's impossible to create invalid object references. null is just a singleton 0-byte 0-slots object. This makes it that the GC can be compacting if it so chooses. It would be nice to be able to ID objects for easy hashing & equality through i64.eq, but that's easy enough to roll on one's own if really necessary

Ideally from there objects should be able to refer to each other across wasm module boundaries. Probably a minefield to come up with clean semantics on that though in a multithreaded world

Another key property here is that it does not expose JS semantics to WebAssembly. Which I feel is important, but that's probably tied to my desire to create a WASM kernel which executes all programs in kernelspace except inside a JIT'd WASM sandbox

Weak references could be marked as an 'last Z of the Y object references are weak, ie, may randomly become null if the only references to that object are weak'

## Day Sixty Nine

*2017-06-02* · https://www.patreon.com/serprex/posts/day-sixty-nine-11529597

Stayed a couple hours late today preparing for [the open house](https://www.eventbrite.ca/e/mld-anniversary-open-house-tickets-34623382469), so only got around to [getting the code to actually be valid wasm](https://github.com/serprex/luwa/commit/daaeb2a8d3902bf1210a51706fb2bfe832259bad72f8350a087fd938d44ed67d) again

## Day Seventy Two

*2017-06-05* · https://www.patreon.com/serprex/posts/day-seventy-two-11572950

Saw a write up on a [Racket based 6502 assembler](http://pinksquirrellabs.com/blog/2017/05/30/asi64). Which pretty much reflects what I've been dreaming to do with Guile. So I've started on that. Which means learning Guile.. and Scheme. So I've got something, currently working to get wawa files to compile with a few brackets thrown in

## Day Seventy Four

*2017-06-07* · https://www.patreon.com/serprex/posts/day-seventy-four-11606631

Trying to figure out how to implement parser combinators in Guile

Got a copy of node 8. My befunge implementation worked out of the box, competes with bejit pretty well. However it's failing to validate luwa's rt.wasm despite Chrome & Firefox being able to compile & test

## Day Seventy Five

*2017-06-08* · https://www.patreon.com/serprex/posts/day-seventy-five-11622203

So decided to start writing the Guile code backwards. It seems scheme doesn't even have a good builtin syntax for destructuring cons cells so my ideas that this might draw on my Haskell experience is seeming wrong. So func is..

(define func (r-seq (rule params) (rule locals) (rule code)))

code's definition is a plain (r-many (rule instruction)) while instruction carries all the meat. This reminds me that I'll have to include in the context depth/locals & function-index parsing will need to draw on a symbol table if I don't defer making sure the name is valid

So in all this I'm of course wondering when do I raise the flag & get back to writing wasm in the raw wawa dialect I've thrown together. Maybe looking to use a templating engine with lua or javascript. I can't stand templating. I often seek to avoid aspx files for html which start with a JSON ajax handshake to load the dynamic portion of the data. Which has some pretty good properties when that initial html can then be cached. Which of course isn't relevant here

Watched 'hammock driven development', convinced me to go to sleep sober tonight to think over this stuff

## Day Seventy Seven

*2017-06-10* · https://www.patreon.com/serprex/posts/day-seventy-11660353

Committed [wagu](https://github.com/serprex/luwa/commit/f7f1133fd8daa87d7445b1878cccb6a33869f42c272aeef5cda8c51c1c9639f9). Might as well get it into source control. I'm getting to the point that I've got basic functions to produce an AST of the code & from there I just need to add in codegen. Could probably skip needing a parse phase if I made the code less flat & input a bunch of parentheses

Somewhat tempted to roll my own lisp for this, then yield & destructuring could just be there. But this tangent has already gone on too long. I'm also checking in wagu at this stage because I'd like to set it down & get back to Luwa itself. Was a nice vacation in Schemeland. Mostly learnt that I don't really like Scheme. Parantheses weren't the problem. It's that everything looks like it might be a feature but then it turns out it's a primitive that you have to turn into that feature. & documentation is hard to find because mostly you run into Racket's docs. (help let) didn't give anything. I really wanted to be writing Scheme with Haskell syntax... and semantics

Too bad GHC is huge so I had to uninstall it

## Day Seventy Nine

*2017-06-12* · https://www.patreon.com/serprex/posts/day-seventy-nine-11688867

Decided to get back into the swing of thing with actual development by getting in-browser testing, [fixed up GC](https://github.com/serprex/luwa/commit/8f38ff19adbe8d8a05d3dd295b470a973c7d73a67fe68f5968ad9035fd8baf0d) & now know that it actually works. Real shame node8's wasm validation is broken

Left the 'echo' function in there as it was very useful in doing printf debugging. Which is how things'll have to be while browser's struggle to support wasm in their debuggers. Would really like to have the stack being inspected. Was able to actually reduce size of wasm blob by optimizing jump tables & inlining

Bugs that were fixed in the GC: incorrect order of arguments to memcpy8, util.readuint32 ignored index param, name typos were making calls to gcfix a 'call 0', wasn't checking mark bits in move phase, was returning rather than breaking in pointer fixup phase

## Day Eighty

*2017-06-13* · https://www.patreon.com/serprex/posts/day-eighty-11708388

10 hour shift cut in on doing as much as I'd've liked

Mistyping shift as shfit caused me to notice the odd rendering of this font where it drops the dot of the i after an f

[Morning got rmroot fixed](https://github.com/serprex/luwa/commit/a6bdd51b55a23813ca4a9398a01ac246776f234b4f8c113318efade7d3967b0f). Also added in reading Lua strings back into JS strings, but didn't commit. That got bundled with [the evening bunt](https://github.com/serprex/luwa/commit/818ec9f2171532928bf6bc8b7c156baead8a7abdb77747d87509714fc59f6577) of encoding local entries with RLE, shaving off about 40 bytes

Patreon's text editor is getting even worse. Now it's consistently breaking when I add links. I've had to create-link, save, edit, create-link, save, edit. After being unable to create-link during the initial write up. Previously I'v had it mess up the cursor, after create-link any attempt to type has the cursor move before the link. Wish I could just write this up in markdown

## Day Eighty Two

*2017-06-15* · https://www.patreon.com/serprex/posts/day-eighty-two-11743594

Fixed some [little bugs](https://github.com/serprex/luwa/commit/2406dc65093c3031079bdddd217119c201acd34e92933f61e6767c9f8b72aecc) last night, getting lex to terminate with an empty array

Fixed some [little bugs](https://github.com/serprex/luwa/commit/25a3f7e39564ef783a16d1bcb734205d0db6ba9b644e87a9be5c4ae63f485687) this morning, getting lex to terminate with basic tokens

Then fit in implementing [identifier lexing](https://github.com/serprex/luwa/commit/7b445af465d0acbf5e7459b534abefb852d3bd57636d693bdd7b1a41c603b202) before/after making an after-hours hour drive by at the office

Included is a commented out idea of what kind of macro facility I'd like. Pretty tempted to take a dive into implementing a wasm forth *warth* once I finish the lexer

Other direction is to sketch out a bytecode VM, leaving parse/compile to JS for now. Lexer was a bit of an experiment in what it's like to program in this WASM environment I've made (both tool-wise & rt-wise), ideally I'd like to go the PyPy/Rubinus route of trying to implement most of Luwa in Lua

PS I think the identifier's character scan is a little cute, despite it checking character classes in the order opposite of their likelihood

PPS new Patreon theme is a bit is a bit too CAPS LOCK & light-themed for my tastes, but the UI isn't bugging up on me, so that's cool

## Day Eighty Four

*2017-06-17* · https://www.patreon.com/serprex/posts/day-eighty-four-11776095

Fixed some issues in pushvec, made a pushstr, use that for [quoted string lexing](https://github.com/serprex/luwa/commit/bfc57f98dfb2c22f4ad212e8c5585b7a3a93f00359210883631205b873a58e90) & convert the token stream to using it, ran into some lexer issues with the string table, need to investigate more (adding 'local y = 2' to the ui.js tests cause it to loop infinitely)

Looked to see if there was much existing work in WASM Forths, didn't seem like it

## Day Eighty Six

*2017-06-19* · https://www.patreon.com/serprex/posts/day-eighty-six-11811089

Spent yesterday & this morning in a [deep dive debugging session](https://github.com/serprex/luwa/commit/2204221736454c9e24c3cb95d957e726abc73fd1d56f9091c82c44f6da477ce0). Was getting suspicious of bugs as deep as hash or eq. Mostly found out tables were totally broken & fixed that. Few hours later got back to [fix up a couple faux pas](https://github.com/serprex/luwa/commit/ed9cc71ea7772ac467a9410416240f010feef20c5cef25f275c5255d8cc3645b) in the lexer & memcpy1rl

Still to do: string escapes, square bracket strings, & the most difficult thing to parse: numbers

## Day Eighty Seven

*2017-06-20* · https://www.patreon.com/serprex/posts/day-eighty-seven-11840327

[Lex multiline strings](https://github.com/serprex/luwa/commit/f1586644f1f35e0107dad95a97a34d05b3bd2c47d11d254ec183032387be8fe5). First it was invalid because I didn't propagate types to all the ifs/loops which never return. Sketched out 2 example strings on paper to keep track of variables. My initial sketch thought i was anchored on the first '\[' but it was being incremented. For now that's still having i be incremented when a \[ is hit, then decrementing it if we get into multiline strings. I was computing the src parameter of memcpy before the call to newstr, but whoops, life's tough when every call to malloc invalidates all your local pointers. I forgot to remove the src calc so I ended up adding src to the pointer twice. The whole br\_if-drop pattern showed up quite a bit, should review how that can be applied to the rest of the codebase. I copied 91 for scanning for the end-of-string marker, needed to change that to 93

## Day Ninety

*2017-06-23* · https://www.patreon.com/serprex/posts/day-ninety-11962765

String escapes were [relatively straight forward](https://github.com/serprex/luwa/commit/fd942f0c94bed84c05346e979170f6f10825613611a093d4b4c9e0316f6e2087). [\\x](https://github.com/serprex/luwa/commit/12d071cf84e87892c5fcffb1cc1560e72db208e8df1c4d0f445b1e2a04aaba81) included creating a helper function which'll be useful for parsing hex numbers. What was missing were tests & \\u, decided to [start with tests](https://github.com/serprex/luwa/commit/be960773600de126a12025f153964d5b35874bbd13dcc760ee36dcbe548fb602) for once. Which found a bug in tmppop

otmpstack is looking like it's going to become the callstack. Just need to add a method to pop it to a specific length etc in order to handle multiple return value opcodes. Which is getting to the desire to replace lex.js with this lexer (after doing perf comparison), update ast with new token format (switched to 4 byte ints over LEB128), & dive into a WASM interpreter for the bytecode. Which'll also require making the bytecode an actual bytecode, since I currently cheat a bit with putting larger-than-byte values into the array

Still need to implement \\u. Should work out how the ABI will deal with exceptions & coroutines

## Day Ninety Three

*2017-06-26* · https://www.patreon.com/serprex/posts/day-ninety-three-12095052

Wrote [\\u](https://github.com/serprex/luwa/commit/b500abb0c548b115985d204c7157d868d3d866711abb03ac6a8160980309455f) over a quarter hour, referencing libcore's [encode\_utf8](https://github.com/rust-lang/rust/blob/fd9d7aa2cf76c949633cb4156642654238c03921/src/libcore/char.rs#L482). Then this morning I was reading Lua's lexer's source & noticed a \\z, so [I did that](https://github.com/serprex/luwa/commit/a43adb4675665cd6d0513f234d9036e2258f0e968fd8a6e9489fc5e9b4b7332f). Kinda neet that one can test isspace with 9 \<= x \<= 13 || x == 32. Onwards to having the lexer able to lex something useful, [integers](https://github.com/serprex/luwa/commit/9e7763523aeabfbf7b666d1c7f7d4cddfd53f84f32b027ca53878e50969e9dbd). Decided to take the opportunity to finally optimize string equality to compare in [8 byte chunks](https://github.com/serprex/luwa/commit/350b4ca13ff0c83de2b9e9c29df5e5a9b7d33a428335f5c738c8f9d353ebe9a4), splitting up [cleanup](https://github.com/serprex/luwa/commit/1c9e7ce37ea40df91f173e44b9f01676c10a3719cfb2ea9571955490245350aa) from that portion

At this point I'd like to touch vm.wawa, I'm thinking the first stage JIT could actually be producing a hardcoded sequence of call instructions, don't know if the WASM JIT'll inline the calls whenever that happens to become hot. Wanting to keep the output compact. Calling convention of opcode should use tmpstack as the lua stack. My JS Lua toy used generators as API, tmpstack won't be sufficient for coroutines. So I have to have a function take its stack & base as per toy. But this feels like coroutines might end up eating up indeterminate call stack. & this doesn't allow pausing the interpreter in order to let the page refresh. So I can't use the WASM callstack

It's important to get this at the ABI because if I decide that only the VM stack is resumable then I'll get into not being able to properly call into RT code that calls into VM code. That might be alright if I implement all that functionality as VM code. Might end up adding a VM bytecode assembler. Depends if I can get a sufficiently good bytecode optimizer implemented

Opcode returns 0 for next op, 1 for yield, 2 for throw, 3 for call. This is seeming like Python. Perhaps create singleton objects to direct this which get pushed to the callstack, making it a manually managed callstack rather than a pure paramter/return data stack

Ugh. Maybe I should focus on tagged integers first

## Day Ninety Five

*2017-06-28* · https://www.patreon.com/serprex/posts/day-ninety-five-12203928

Implementing [decimals](https://github.com/serprex/luwa/commit/6f60d108e58f1b7dfbc6e97a3ea8e72908d46a7b46b9c38c6ffff957729737a2) got some test coverage into wawa's untested float handing. This left hex & exponent bits, had a clearer idea of how to [tie hex into things](https://github.com/serprex/luwa/commit/b22515e5c00c7aa69a4611c69ab2c6d8152731fa7d1c23f739438dab47b894c9), so did that, mostly tweaking decimal code to use chex instead of converting ascii digits to integers inline. Took a break to try tune a Werewolf strugging to finish Act2NM which previously had all negative res, Dark Clan Crusher is not a good weapon for the build either despite the +2 to all skills. Afterwards implemented [e/p](https://github.com/serprex/luwa/commit/1dde70cc665c1558164934a46f8d75aef547bb399e19ea34ff3b65070d780307)

The implementation is pretty forgiving. If one ends code with '0x' it'll lex it as '0 x', additionally it allows such numbers as 21.5p3, 0x.ae, probably 0x. too. Made sure to include .23 in there but I should test that

Fun bug during dev: 0x2.1 produced a token stream of '0x2.1 1' which had to do with me having a 'br @fltloop' whereas the br was inside @xfltloop. I keep wanting to scope labels. Should disallow invalid labels while I'm at it

ALSO, I'm thinking I should investigate the use of indirect table calling to enter into the VM environment, at that point things'll get really messy as I work out how to stitch the runtime into dynamically generated code, but only alternative seems to be reproducing the whole RT for every VM gen

## Day Ninety Eight

*2017-07-02* · https://www.patreon.com/serprex/posts/day-ninety-eight-12423754

Shower thoughts reminded me to implement [+/- for e/p](https://github.com/serprex/luwa/commit/9aefba2dd77c646fb4c21f8ad1d7897c4b63c65c289ae00413206222bb3d5bf9). Have started sketching vm on paper. Started a [Lua prelude](https://github.com/serprex/luwa/commit/10670367f4842481d08b6b9e622620a7a24d2280c861bf3a871c1e1182f6750a). Removed [labels from func](https://github.com/serprex/luwa/commit/b3af33286ba57920db108b1ef56a1300ce0f5f2cdc710773d350c70836df97d2), I think I can essentially implement it as a vec. So many offsets. Also my hashing is broken: it uses identity as a hash value, but identity changes in compaction. So either rehash on compaction or have a global id counter. I could defer rehash. If I have a counter I need to store hash values in vecs & tables. Potentially not vecs if I don't allow vecs to be hashed. Brings in the concept of having a with-hash/without-hash monomorphisation process. Which gets into more codegen which means taking a dive into trying out Forth. Would also be useful to come up with a method to name field offsets because too many bugs happened when table's layout changed to have capacity stored with the buffer

## Day Hundred One

*2017-07-06* · https://www.patreon.com/serprex/posts/day-hundred-one-12516452

Decided new assembler will be a [Lua DSL](https://github.com/serprex/luwa/commit/0cbe9e143da6832c22d473bb456cf14547ce9521da29bc3c55428b51a0606b56). Evolved that over this evening. Amusingly there are [no string literals in the generator code for std](https://github.com/serprex/luwa/commit/bbdaa3f9de651d4cc683a1b1a3f8341c79c6ad14390f4291e653ba24c9399216), so so much for f 'x' application syntax. Would prefer the DSL in Haskell. This is looking alright tho, have some ideas to execute function blocks with an \_ENV set to get the method from the function so one doesn't have to spam 'f:' prefixes, would require binding methods inside the func closure in order to make self an upval

So going to focus on getting this new DSL both working & ported to. Then I'll update the code to not use hard coded offsets for fields. Also included is some basic type inference so that the assembler can both type check & use that info for good & evil

## Day Hundred Five

*2017-07-10* · https://www.patreon.com/serprex/posts/day-hundred-five-12803940

[Development](https://github.com/serprex/luwa/commit/0c84f520765b17614ab691150ffd889b6e55464e77829e613a3ed0cee2b7f479)[of](https://github.com/serprex/luwa/commit/5369d6e0767f0756860157be6e7c70e92304f138a5321a0918b3f953613d5fca)[the](https://github.com/serprex/luwa/commit/15dba93da2b3dea24d120b125069e705f6916a511757740de6817d2e1c81f6ca)[lua](https://github.com/serprex/luwa/commit/5ced33641699b2b551eb36e27ba983a044f126c3523b5c7f4a58de0d7af602ba)-[as](https://github.com/serprex/luwa/commit/5bc803e8ef8341559fd2df8000ac6168bf8abf29daa572ace2672a549ef44750)-[macro](https://github.com/serprex/luwa/commit/e7bd9ba521240d8276f8d50c9cc09ade44d1c1f7e54a6e3835695d7701afda3f)-[lang](https://github.com/serprex/luwa/commit/7f92340f05a8af1e636e529e4d677f7470e69b52fb7d32b77f33af1bac4bf643)[assembler](https://github.com/serprex/luwa/commit/c9a96de390aaa46011cb06dc645e5d81268f976d26c201e08c67459c38fdaf98)[is](https://github.com/serprex/luwa/commit/2bb579a96cc6c15d2ed26d9beefaf7baa42208908bc1b9cb37e7badddf5803f1)[almost](https://github.com/serprex/luwa/commit/8368a2952016de5c84e4545158e097a0436c71aa1218a988a3e0b1e415f1e112)[working](https://github.com/serprex/luwa/commit/12466a59e6c9528fd4331d13a09b199bf08718ccb42e0f245df47fcb852a3c4e)[.](https://github.com/serprex/luwa/commit/19b6f860c4dccda93f80bddee55e8f1db5b4e2fdfb2d9a3ceb19d4af3280fd90)[.](https://github.com/serprex/luwa/commit/5ce6cd097feee9d15ff95dc14abad5112c9fce56995bb3706aa6dbf3e572af1c)[.](https://github.com/serprex/luwa/commit/bf152c2430e5e91aca3153356d10fe1569e0a60f0ff6d9cdd6fbb7ef08f86814)

Sprinked in there is implementing table.insert/table.remove/table.move/table.sort in prelude.lua. Tested prelude some too, got to fix up print

## Day Hundred Six

*2017-07-11* · https://www.patreon.com/serprex/posts/day-hundred-six-12873492

[It works](https://github.com/serprex/luwa/commit/034b68239f40a2cf7b593fd4adfb5d09745e010b07d36c595d3efb2c0f635872)

[Cleared out the old](https://github.com/serprex/luwa/commit/456e9146d23470f5cacf99c591f98a487d04068e833fa1aa410a50156322e61e) 

Now to transition to field access by macro. Was planning to do that today but then I ended up on enigma-dev's IRC & got chatting with Josh whom I haven't chatted with for a couple years. I really need to learn not to discard these human connections I make, seldom as they are

## Hundred Seven

*2017-07-12* · https://www.patreon.com/serprex/posts/hundred-seven-12902600

[Simplified local declarations](https://github.com/serprex/luwa/commit/63c21d15e52a161a33c4a39a61ffa1c8e5b2a88e72adb07892f82f3b82f457a7). Having the API match the WASM format ends up making the code simpler too

[Field offset stuff](https://github.com/serprex/luwa/commit/7f3f438e928acf407ce0fd2cb2f9d5d489329d490c9aafc6159468fb801216db) turned out to be really easy, this is kind of doing it in an easy way tho. Ideally I'd like to capture information about objects in the type inference, have a whole subclassing thing going on, but we'll see if things are well enough without. Unsure how to make a clean type-dispatch macro too

[Data](https://github.com/serprex/luwa/commit/340eac7b1ea06c26cf52bc8090cb304246c329c7e5af74f3e059c0a93136dc76) for simplifying init. Kind of neat that 'eqz eqz' gets to be a byte shorter than 'i32 0 eq'. Don't really like the choice to have both a static index & computed offset for data. Should've had i32.add included in init\_expr spec originally & dropped the index field

## Hundred Eleven

*2017-07-16* · https://www.patreon.com/serprex/posts/hundred-eleven-13021030

[Development on hold while my spare development time is invested elsewhere](https://github.com/serprex/backend-coding-challenge)

All I've done is [pairs/ipairs](https://github.com/serprex/luwa/commit/0ba37b726238add9cef1186fd3822cfd428309fb9234351d1bf0b513d7d4159d) while reviewing how I'm going to go about attempting rt/vm.lua while remembering that I need to update ast.js to use the wasm lexer

Also found a [bug report](https://bugs.chromium.org/p/v8/issues/detail?id=6204) for the wasm validation issue in node

## Hundred Nineteen

*2017-07-24* · https://www.patreon.com/serprex/posts/hundred-nineteen-13254527

Did a bit of cleanup over past week still

[The commented out lxaddnum macro is no longer a dream](https://github.com/serprex/luwa/commit/fdfce1f65ab679ec94e8a4aae380f196526c647bad12ebd9e54f2688d6112068)

[While attempting to drop in the wasm lexer I realized I'd forgotten to tokenize keywords. oops](https://github.com/serprex/luwa/commit/177565143b861e588d9a8bbc1e1d226c020b01ad9d566c50e1eeedbe36754e9f)

[Came up with a suffix sharing pattern in kw parsing](https://github.com/serprex/luwa/commit/5af534ef5ce25686933588b240859449e60bc49db711c4b077732dab308a22b7)

[Turns out that pattern applies all over lex](https://github.com/serprex/luwa/commit/0215422b3ef3933a1b1281cdd4db97b79b559b5a1561a66872da577bfcff0f4a)

[Table sections](https://github.com/serprex/luwa/commit/26407ea9fda6743f509221dc0c9ad20c5655c4f396af3604cb7d3eae93f435da). [Continued](https://github.com/serprex/luwa/commit/26407ea9fda6743f509221dc0c9ad20c5655c4f396af3604cb7d3eae93f435da). So in trying to figure out how I'm going to do dynamic code loading & builtin functions, I've kept coming across Tables being the 'how to do dynamic linking' thing. Finally starting to click: Tables allow for boxed functions through their integer representation. Alternative would be making a hard coded br\_table 'syscall' function. Now that I think about it I kind of like the syscall approach. Thinking generated wasm can be appended to the table (or replace indices), but that'd have to be worked out with CALL\_FUNCTION needing to not push the wasm callstack depth, only the reified stack depth, in order to have straight forward YIELD & other goodies

[frexp](https://github.com/serprex/luwa/commit/1e06aca7be6e86c917cc9fd1a6fbe528617cc1b57483ad02a9d0394a8e114214). Thanks musl. Some really gross frexp implementations in the binaryen test suite, giant br\_table over if x == 0 else if x == 0x7ff. Going to want to revisit this after having added a datastack in order to have a str variant of the vec tmpstack. Will also have to really figure out how the whole builtin ABI works for math\_frexp

[lx.length was undefined](https://github.com/serprex/luwa/commit/9aefbad8b02ea0d8a60f86af0ce6fa0b663b1ac14033330afe31fb1112b68adb). Lex2 now gets as far as runbc, where it explodes with some ridiculous arg value. Kind of surprised it gets through codegen at all

[Previously mentioned datastack](https://github.com/serprex/luwa/commit/94012cf2c0ec59b81e16444867afeba481b2c37fb006bb471a192b8c2feb3506)

[I-have-no-clue-what-I'm-doing wordcode sketch](https://github.com/serprex/luwa/commit/0376c07b87bcb157d92b831fdee7a5d2cacbec1783bfc16898811a941816aa0c). Just need something tangible to bounce ideas off. Kind of weird to talk about something as abstract as code as being tangible

## Hundred Twenty Six

*2017-07-31* · https://www.patreon.com/serprex/posts/hundred-twenty-13538197

[This kind of commit feels good](https://github.com/serprex/luwa/commit/c30b150b9fc67c5be6d86380aa007a193a8ee0677d98ce745779d89285fb8c1a). Don't even care that it's moot when that bit of code never worked to begin with

Completed a goal: [Be able to run with either js-lexer or wasm-lexer](https://github.com/serprex/luwa/commit/9709ab3607c1589fb23b039f0e9e026dd5f3872fa1cfc4b6cd49b71e2e4920b0). Being able to compare outputs is really helpful. Funny bug fixed in that commit: identifier parse would exit if an identifier ended at the end of the string, so was able to get test to work by appending a space to the end of it. Went with fixing the issue rather than coding in an always-append-whitespace-to-code hack

[Punted float-int equality edgecase](https://github.com/serprex/luwa/commit/ca1d9a5650aff480db90a5ba191924faec7a38998702506afedf594bd7a1dbb4). Iterated quite a bit on how best to check the float xor int check. Also learnt that C likes to have integer/double comparisons not care so much about whether the integer is actually equal to the double, only the integer as-a-double. Feel like that kind of looseness permiates through languages, up to even the likes of Python where bignums make one feel like it should become all the more strict about equality being equality. Oh well

Oh also ended up learning that memory index for a data section isn't the index in memory, but the actual memory instance. Easy to forget there's future-plans of multiple memories & tables

Suppose that was after having gone to continue fleshing out rt/vm. Found that it'd be nice if pushvec was a buffer object rather than some weird index-on-tmpstack with some-length-from-somewhere. Been thinking of making specialized type for growable strings/vecs. Ended up being one type, just a length & pointer. May want to eventually specialize vec to not scan past length in mark phase. This put the repo in a bit of an everything-is-broken state because I decided to drop the previous pushvec code in favor of this new buf type. Which meant refactoring the lexer

Refactoring was getting past rt/make's validation, but was failing to pass browser validation. In the past it was easy to go through the print out of wawa.js. rt/make instead spits out decimal bytecode for each function. I end up going with Firefox's offset errors & looking up the issue in hexdump. Clearly non ideal UX. So implemented stricter stack depth validation for blocks. Turns out I was leaving a bunch of stuff on the stack with various instructions so that broke a lot. & then call was broken because translation was happening in the same phase as type resolution since params only executes in translation. So refactor params to go before return type, passing params as params to lua func. Can probably cleanup section output now that I don't need to run func's codegen before type section is output

Overall binary size has increased from [this change](https://github.com/serprex/luwa/commit/069f8d3c4f3cb72c5ccc2cc87a778ad11ea0058518d5e2d1f678a5c58fc27ec2). But I think there's more room for compression & long term I expect the abstraction of buf will allow less code duplication. Monomorphization be damned

## 80

*2017-08-02* · https://www.patreon.com/serprex/posts/80-13601752

Yesterday [basic refactoring & stack push ops](https://github.com/serprex/luwa/commit/490328758d11bf5f4da28223f39447098eab960964da7a9c8fa1b787bbef84a5)

Today [return & pcall](https://github.com/serprex/luwa/commit/029be76282e336620f18cadb770762ea650739ca1ade0cec9fb6caeecaf3336f)

Tomorrow.. we'll see

ofc this is all very broken progress. The core ideas being pushed so far are summarized in [the comment atop vm/rt](https://github.com/serprex/luwa/commit/029be76282e336620f18cadb770762ea650739ca1ade0cec9fb6caeecaf3336f#diff-bd31a30295ec7240668c6fe2279b2a3eR1). Tempting to shortcut stuff like BIN\_ADD like I did in the js implementation, ignoring metatables, but I think it's really important to address the fact that all ops can get into our callstack mess

## 85

*2017-08-07* · https://www.patreon.com/serprex/posts/85-13712200

So pcall needs to be rewritten

[Decided I should avoid repeating info between stack frames](https://github.com/serprex/luwa/commit/263210fd0924b4c3c1fb49fbb88756e6c3477ef685291915fd64bf1f3e93991a) & stash coroutine specific information at the beginning of the buffer's vec. Also realized that I can't use tmpstack because a coroutine's caller needs to be able to return before the coroutine is off the stack

This came off to me as slacking from the real task at hand: [implementing opcodes](https://github.com/serprex/luwa/commit/d9bb473bb09c67266962121c8262e44c863f7a04c925d327dc2f37c91826bb19). Those two are straight forward as they're only used with table construction & can therefore avoid any metatable semantics

[Don't break the build they say](https://github.com/serprex/luwa/commit/3b32b82c9e2b97409b63d0cf1a059079adbda3ba3d3dcd074d80403695e6bcde). You'll break your nose they say. Chattering by windows, pitch ascending until I shatter

Really need to address the monster in the basement: [metamethods](https://github.com/serprex/luwa/commit/48157f07c0fe483805930ed2db3168d09b11b5f7504256738c2fe6932959b251). Having any opcode potentially getting into having to push a stack frame means I really need to come up with a concise macro system to handle stack frame juggling. So far am working out the [stack push](https://github.com/serprex/luwa/commit/fda795801074b205a9c9cc624566b81eaa9dccc1683daabbb7d876a26c0c0f47). Also included some rt/make clean up I've been itching for ever since I fixed parameter types to resolve at func's declaration site. Codegen can wait until code sections are actually being emitted. But anyways back to [stack push](https://github.com/serprex/luwa/commit/70adc725d311d6690a11ad0309cd3ff8940c7c09d71a016d9bd383c370a0ff16) & [not double dipping otmp](https://github.com/serprex/luwa/commit/b424226d60929c3851e462bb9071e804199fa1b0cc0450e2e91d3e119e0f6e7e) while trying to not [break the build](https://github.com/serprex/luwa/commit/4b0d1431f6db50ded8397f6ee8ba017cd95e0d830ff6f40df7bf6521b6728cf3)... [Rerevise the lua stack to be a coroutine object](https://github.com/serprex/luwa/commit/15a7b324da964933f0292b376d83b56167051b123a4272675254603ce508be43), not a buffer. Coroutines aren't allowed to recursively resume themselves so at any given time a coroutine can only have one caller to yield to. It was getting kind of painful having to reload the equality metamethod through oluastack -\> 1st slot of stack frame object pointers -\> add length of buffer & pointer to dereference table -\> dereference to metatable -\> dereference \_\_eq. I should really just declare one of the unused flagbits a pinbit. OTOH I should leave the gc alone when there's an in progress RFC for wasm that's going to flip my garbage world

Once I work out a clean way to handle returning I'll be ready to start preliminary testing of rt/vm

Meanwhile added some stuff to prelude: [xpcall](https://github.com/serprex/luwa/commit/dbe8d309331dfd45bea6f5286656b19f2fc09f16bd7da6532ff22a3d4f92c1fd), [coroutine.wrap](https://github.com/serprex/luwa/commit/7c76e6f94aa691100703ed13ffaf3921414d5405239b9c2346960f5077951a56), [etc](https://github.com/serprex/luwa/commit/145403a5ed629a9af01268f9a667a464de39837241256f6f35560cbc7f934d98). Important to work those out to verify they shouldn't impact the core ABI

## 87

*2017-08-09* · https://www.patreon.com/serprex/posts/87-13756920

Started falling back into smaller commits

[rt/vm churn continues](https://github.com/serprex/luwa/commit/b6925088be2ac4c2f0ac5f5eaec64076d5394ca43013f717139ed103dd62684f). But it's coming together, I've got a new version of [pcall](https://github.com/serprex/luwa/commit/3442d05994ea758ae3c9708fd8392da14cf56310f402e01bb1e642e6b89b4e9d) thrown together, the code's been moving towards [variables over comments](https://github.com/serprex/luwa/commit/0d021be4d56b563055c97825a84676e1196d730e6debb67a2a45474d56bcdac8) (need to fit that into an interview: "I don't think comments are necessary, just less than 6 letter variable names"). Code's nearing a point where my goal of cleaning up the code & hand writing some bytecode for it to execute is becoming clearer. So focus turns to [fixes](https://github.com/serprex/luwa/commit/b46a7fc715a703ba57c4ee29d96fd509cb635827cd21351f4c7504a799af5d97). Implement logic that copies a [coroutine's stack to its caller's stack](https://github.com/serprex/luwa/commit/ae4b4b4fa61fb4e58caea4113ee3be3bd865a505dcba0f029fe21b25a4521589) upon completion (going to want to figure out how to try reuse logic between that & coroutine.yield). Got around to some [backlog items like whitespace cleanup & having hash(1.0) == hash(1)](https://github.com/serprex/luwa/commit/c24f417a0918a239ab815ce676a300e6abda9663fecac53852be640b7ea50bcd). Was really hoping there was some magical f64 hash function that would just happen to map integer equivalents to their integer values, but nope, surveying other language implementations failed to unearth such a beast. Also added the id field there. Went with a single id global since it's a bit of a misnomer: it's a persistent hash value. It isn't an id. Didn't actually add in machinery for that idhash stuff until [afterwards](https://github.com/serprex/luwa/commit/ed46c1d5735c9ff730b781f1dd23190d5a2f53d286832de9a89fe3eb6464c966). Included there is my finally dealing with having to execute 'rm rt.wasm' whenever an error is thrown during codegen. Don't know why I let stuff like that hang for weeks. So all this vm/rt churn had rt.wasm up to like 8100 bytes so I decided to shave the yak & [remove odatastack](https://github.com/serprex/luwa/commit/433dd476534b92ac9228e7c604c26228eccc3e2ec5983e1a2e7fbdfd2ec0d7fb), [remove otmpstack](https://github.com/serprex/luwa/commit/becd90c6fd4fb96a231ada586185417510822ae937a1766eb18ae8d53b78e020), down to 8004.. & add in some [static data](https://github.com/serprex/luwa/commit/b6f2d00550e5d1da256502ad522b8d776f19eed8063889f1ad3ff87dc3c4f109) to get it back 9662

String data is pretty sparse. All those 4-5 length strings end up needing 6-7 bytes of padding. Type value breaks up runs of zeroes so that one can't straightforwardly break the section into multiple data segments. Could sort all the strings by length, implement loops in an init function to write in type/length. Alternatively implement a basic bytecode to compress to & interpret it. Don't think wasm bytecode is dense enough as an encoding format. All of which should take into account how it interacts with the gzipped size. Executable compression is a whole other topic I'm not going to get into further

Now that I fixed hashing I need to fix the lexer to not map 1 & 1.0 to the same constant. Thinking integer hash should not xor higher 32 bits

zzz

## 8d

*2017-08-15* · https://www.patreon.com/serprex/posts/8d-13864320

Feels good to get [coroutine.status](https://github.com/serprex/luwa/commit/06b33b48793b302e47926097fd05e28a8c76d8c3d2025656311e01e910c622ae) out of my head. One of those trivial things that kept intruding my consciousness. Also stack machines are hard, was visualizing AST, so figured tee load i32load i32load would be fine.. whoops, i32load doesn't go to a different stack

[coroutine.running](https://github.com/serprex/luwa/commit/4324542bd850eca4acc3bc51361f330fb35e7f831ddb13370b6f212fbdc84819) [coroutine.isyieldable math.abs](https://github.com/serprex/luwa/commit/f121dab97a9af11e29bd33ea382526c806f118496ae6b5ca9880961e3497d186) [whoops](https://github.com/serprex/luwa/commit/7c8d9a9cc848aecb01fae656ce3225a3abdf6b94ea9f9cb7843f84e93043fb2f) [whoops](https://github.com/serprex/luwa/commit/89e3fc171825f35200e06528d309c8d796cd5b413c14af530d43627792665563) [loadfile](https://github.com/serprex/luwa/commit/512f5d729b258425a4e40333ace28d5b271801ed7f3ef43c7aa31b836e8d616a) [whoops](https://github.com/serprex/luwa/commit/31fa7fac01842039075f85c84cbe03b5c0f0d766abbbad324e6fa95368aeaf11) [math](https://github.com/serprex/luwa/commit/7d3f0193c706072c87b84f5f7f9af50161ad1f400ef9780ff33ec56164449987) [whoops](https://github.com/serprex/luwa/commit/efabd42cfd33368ade2b3c63a382619300e09c90ecd8b3bfeb54d7c9b322ca1b). It's important to get all sketchs out so that when I change the ABI yet again I'll have that much more to rewrite

[select](https://github.com/serprex/luwa/commit/502cab03d88028a4929582c3fae790c14a6da41da6793bc1cbdf3eaed5fd55db). Didn't realize select returns multiple results, complicates things a bit. Also have to get into select('3.0', ...). Realizing the abundance of coercions leads to fleshing out tonum/toint. Perhaps toint should return an i64. tonum a bit torn given it's polymorphic return type. Easy to tweak that later

tonum/toint gets into the idea that I need to start breaking up rt/vm with [various small functions](https://github.com/serprex/luwa/commit/763975a84d0d20591e257d077a7778f9ece8ea7cb8224d8d90c9d11e19f77a04) which will then be composable. Because this inline stack frame management isn't working

[init](https://github.com/serprex/luwa/commit/7195adcb5f980cdff77e3e339ac9f03cec9801be3d3c0bbc9d2fd6fdd3150977). Kind of complicated having to allocate multiple objects, which means making them reachable from root set, while in the midst of creating what's essentially the root set. This also makes it that init will probably get mostly copied for coroutine.create, where the previous oluastack will have to be set as the caller of the new oluastack. Dunno. Maybe I can have init set caller to the old oluastack & then nil it out if we're the real deal

I was going to do [UNARY\_LENGTH](https://github.com/serprex/luwa/commit/35dc4042403118f2e35f51e703c5ec3058beff8e2bb399fe1082bf16fddeb29d) but then I decided I didn't want to write out the whole metacall ceremony again. It's probably a better choice of metamethod to implement than equality since it's an unary op, doesn't have that boolify behavior..

Became ill. Drank too much tea over past couple days. Was able to pierce the veil of delirium enough to get ['return nil'](https://github.com/serprex/luwa/commit/05b0dfc6623cc61519006945170d0b29457e212ef4a4c817bc3fd2bbe5629eeb) working. Also side tracked in collaborating with antiaverage to get openEtG working on https. Got that finally working seamlessly at 5 in the morning..

## 94

*2017-08-22* · https://www.patreon.com/serprex/posts/94-13986819

[memcpy4, broken switch, drop underscore](https://github.com/serprex/luwa/commit/afd65ad9a656f46f40837804a142e642c0ad86b20a7a6506b593468bae062c7a)

Proceed into much switch refactoring: [rt/obj](https://github.com/serprex/luwa/commit/b975c812f4cff96e7328bca1e41f934521b5951292a5892948864bb4907567e0) [rt/vm](https://github.com/serprex/luwa/commit/ec00fccfcc0d456ebf1d8d89af1afb0e2c2fa61d19d5116b810a47d0a8b220f8) [coroutine.status](https://github.com/serprex/luwa/commit/9a85024b5c225e311e4fe276379d39de1dbb63b174424c51bb9a2907c442866c) [rt/obj](https://github.com/serprex/luwa/commit/fb59f0c0e12af11dd2d733dd7a9f9aaf31095223e923c0f75fde92daf5e3a133) [whoops](https://github.com/serprex/luwa/commit/cbd5e83113f6ee77388ea847745644ecccf48a4e53a0dc662c9382fa279831e6) [newstr](https://github.com/serprex/luwa/commit/be5993836c4984cdc549bd5fe0134d7b3b81af5f205f139b5ec1ab4c9ae5eec3) [rt/gc&rt/lex](https://github.com/serprex/luwa/commit/4b1419352540eacfe02901fe001a05f36a7d74fc56ebf498dca45d1132b14660) [refactor](https://github.com/serprex/luwa/commit/58dcaff3c7abd30da17101f0dfbd5f58db665c0c93246e9512839d4d19d0b1d4) [whoops](https://github.com/serprex/luwa/commit/0d330ec341fdd71ae070a2560fcb1345509222aab20b8039a5d2e9a3da6e1ee0) [whoops](https://github.com/serprex/luwa/commit/22a51ba8955d6b0e86a24b8f7ecda27d36374e422e1c6b010702422043baf182) [theory-of-everything-typeck](https://github.com/serprex/luwa/commit/4b3b46eb40e6c742186bcf6880d535d330a214f01e3ab636c23ac02afac8692b) [branchless-allocsize](https://github.com/serprex/luwa/commit/93865de90d0ec7d12c2ab2542e9c67f031d957d7952c1e00cc9f407d07035080) [whoops](https://github.com/serprex/luwa/commit/59c201f296d3def25ec2770cf752ea55d0cfcfdecb2f3b9100009dba239b009e) [rt/lex-for-real](https://github.com/serprex/luwa/commit/aeb5ba59db7fccc1bd58e90956ab4ac34f1700ebf2c035638ffb506100107796) [refactor](https://github.com/serprex/luwa/commit/ef37783c1829456a05ffc0ba3a504c09c95c27c544675f0f2bc83a95f9db6896) [branch-ops](https://github.com/serprex/luwa/commit/4d9928064bcaef7fe561782fb9ace86404122e1a92a816ea2c83158cceb9e43c) [prelude](https://github.com/serprex/luwa/commit/28b40dafd9282e69815ae1cd125169ea7f44e75cad425da25d560c8aa9464f1d) & finally the thing I've been aiming towards: [metacalls](https://github.com/serprex/luwa/commit/1b3afc6bb69c8fdc11cbe6d6aefa131831d8561402800d72979f2641702c6364) 

switch makes this all pretty clean. Took longer than expected to get it all working correctly, could use more error handling. Main goal is the stack frame stuff, pretty simple start, but the first step always takes longer than it should. Considering opcodes for 'reset stack to retb' which can be used to prefix return-push code to avoid a copy there. Also need to write up the store-stack-slots-to-locals prelude logic. Intend to have builtins have wrapper local functions for signatures which then contain some straight up return-syscall instruction. Tempted to have that logic in some kind of near-lua-language that can be precompiled in order to not need the error handling in the wasm definitions. Main focus is getting a comlete call-called-return-returned workflow working so that basic testing can work. Kind of fun working out the calling convention without getting to the actual call instructions

## 99

*2017-08-27* · https://www.patreon.com/serprex/posts/99-14069497

Turns out [unary](https://github.com/serprex/luwa/commit/e81c237473ad2ed19a22998bf3eb75665f2fefbeb4714cf1ce373e2f1a60c641) operators are pretty easy. [Coalescing](https://github.com/serprex/luwa/commit/2421d444d8d854239038d1f6efbfeb0de5aaa500a06f04ed2a2391946150ca6e) is a slow path. [getmetatable/setmetatable+syscall](https://github.com/serprex/luwa/commit/cffce3357ad88bd333c7000898f4e2df806af672f0eb8e60192640e9ce88c0b2). Kind of feeling like syscall could be split up into an opcode for reach syscall. Will come back to that later when I have an idea of opspace usage. May specialize the readarg there to only be 1 byte. In the end syscall is meant for handwritten bytecode. [Split out stdmath from rt/std](https://github.com/serprex/luwa/commit/f716574966c0ea253790f59e3e83bf4b6ceb46cd437d274719cfde7e33032637). Includes capturing globals to avoid global rewrite messing up internal implementations in prelude. Not sure how I'll deal with my use of internal methods. ie io.input():read(x) is how io.read is implemented, but I don't have access to file object's metatable in prelude without instantiation. Don't know, haven't thought too much about files, there kind of out of place in this environment to begin with. [Indexing](https://github.com/serprex/luwa/commit/7712a7f190b0cf254246e569b0a7a9057f3b8a20202e47af2fbcd57b939de76c) is a binary operator. Whole file for [strcmp](https://github.com/serprex/luwa/commit/04764496f0df760e6dce9437cda39122928c6934d570b9433df74dc26153fa50). strcmp is a fun case of where big endian wins over little endian. [lt/le/gt/ge](https://github.com/serprex/luwa/commit/bed32ec5ba9ad48ee3f6e235e6ddb663fd0706cec7f68efbcc30f50da6cc1926). [Whoops](https://github.com/serprex/luwa/commit/21ae3164eb0de7ebc758b9a8a9d55356ee8f74faef8fa409ec1435305d9e0ecc). All this metatable stuff prompts [yet another ABI revamp](https://github.com/serprex/luwa/commit/082be3f3d5ba17568ce121aec097959657794c93da20493900e599179f9a3ec1). At first it starts with deciding to fold coro.obj into coro.stack, the idea being that I should work so hard to optimize out copying in return logic if it's going to bring about copying in call logic, & I can make calls be zero copy. Also [revise init](https://github.com/serprex/luwa/commit/38e915f02257083534d7fd41757d9450e64c72318d6d18096070c10897525eb5) to reuse the oluastack being passed in, program arguments already on stack we were zeroing the length of previously. Then the ABI went full [base+offsets](https://github.com/serprex/luwa/commit/19324acd401126883e6a5af611c8cb74f12d7a9efa973172435b193153f46526), params/locals are separated now, since ... has to exist between params & locals. [First stab at reworking rt/vm with these changes](https://github.com/serprex/luwa/commit/09745027afc070b3203aa043999b0f074fc5d1cdc1f054b88b2109ddc7db6b04), mind's been adrift on this, can't find a hook to grind, adrift in the shallows, face up, sun down, visitors from abstract space, need to close eyes & resume tunnel vision, world's passing me by, I'm not interested in that trolley ride, just need to focus on the little things, things that matter to me

## 9c

*2017-08-30* · https://www.patreon.com/serprex/posts/9c-14116947

[Static handrolled functions](https://github.com/serprex/luwa/commit/0d548c7e272d902508d1fbbbf34c5676835b0880b99a0bff469d45a0929b9c0c)

[select with new ABI progress](https://github.com/serprex/luwa/commit/2af2b35dfc61926408f2a54d0752e6331b6763e47f1276a64804958f6d372107)

[stdlib with new ABI progress](https://github.com/serprex/luwa/commit/6f39bdc17b209b96785ba10f7aed6f89a0e2d8140a279ab61a92df9eff66c06b)

[\_ENV init](https://github.com/serprex/luwa/commit/2384afea6f985464c5fd6bec192e31241d8bffae9e3fd4b84130448fc9f56d2e)

debug.getmetatable/debug.setmetatable really shook the boat. Going to have to switch to a vec of metatables indexed by type for non-table metatables. Have been rolling around in my mind the next ABI revamp: in place locals. The idea is that instead of computing an intermediate & storing it to a stack slot, I can statically map local variables to stack slots. Skips a store instruction. Would want to modify return to take an argument saying where it's return values begin. Currently thinking I'll pop for-loop variables from stack at beginning of this-statement-returns computation. Other part was thinking it'd be nice if for loop variables were stored in local slots because then the stack would always be empty at the end of a statement. But locals-as-stack-slots seems more interesting. It kind of blurs the line between registers & stack. Small step from that to marking functions with a stack-size & having instructions be told which stack slot to get their values from rather than off the top. Difference with registers is the shedding of nested lifetimes, stack top tracking, & on & on

## a2

*2017-09-05* · https://www.patreon.com/serprex/posts/a2-14229136

[Look ma software architecture](https://github.com/serprex/luwa/commit/6289449a7abbd7013eb0c0c295766ccaa45046009f3bc1a45178b42b98c6049a). [Coroutine return](https://github.com/serprex/luwa/commit/464d12129314c51ab653f76e2eb5032d1cc39ab447ca930f0ac7121066379c74). Will have to reuse most of that for yield syscall. Remember that I'm dealing with [shorts & bools](https://github.com/serprex/luwa/commit/95136797e65d4243d35856965b380605a5ab80529918162fd34f800b2f8aaed2)

It's frustrating to've left return logic at that cusp, I recall writing it, thinking 'I need to sit down & just bang this out' & yet nothing of the sort. Late days, leaking into labour day weekend. Off the Luwa path: [Learning preact](https://github.com/serprex/openEtG/pull/36). Eventually realized that the PR had reached a point of being able to seamlessly begin transistion from my hand rolled & thin abstraction layer of the dom to preact. Posting live really helped shake out the kinks. The hard work's left on that project. Good point to get back to Luwa, can't lose touch, it all balances, who am I kidding it doesn't balance, lopsided wreck, but the destination, it's coming together, the idea at least

## ab

*2017-09-14* · https://www.patreon.com/serprex/posts/ab-14370219

It seems I won't have to translate musl to wasm for [basic math functions](https://github.com/serprex/luwa/commit/1850cbf8d989d1c1e22ba027a6a575936a9f50e1214f61c161aff484166ef3bb). I wasn't sure I'd be able to use Math.sin et al without boxing them, & digging into things it seems Chrome at least may've implemented specialized JIT logic for these functions. So it seems that importing Math from JS is both correct & easy

Yesterday I was able to get away from preact drudgery to implement [2-param log/tan](https://github.com/serprex/luwa/commit/3985531bd3dcf77c67fc293d97e35760d0d6e157ef81b1d16cbb97b495296c64). Been adjusting to a new sleep schedule as I'm transitioning to a support/dev hybrid role which involves being available to answer a phone by 0800. Still need to pull my punch out time an hour back

Today I ended up spending my after hours time finishing reading 'Surely You're Joking, Mr Feynman!' & looking to scratch my own itch on [recursive queries in knex](https://github.com/serprex/knex). Issue there roots in an ecs-in-sql schema where entities have types & entity types are entities. It's not turning out too well because there's issues making it that one has to do two self joins in order to also make sure that the type of the entity's type is the type 'type'. Have some plans to get that simplified

Meanwhile I do not want to lose touch so I got the new ABI's code [working again](https://github.com/serprex/luwa/commit/12c671d00580a24cae8da316d8c5d71d41bb7572e490c6c0c9123cf3f3ef8fdb) since that had regressed

& off to some wedding for a week

## bb

*2017-09-30* · https://www.patreon.com/serprex/posts/bb-14619321

[Shed the past](https://github.com/serprex/luwa/commit/7ffe5c597e87ed4696e0ffedc0b73340eef0cfc10c133d132e31ab02e2456f35)

[Try to meet up with the new](https://github.com/serprex/luwa/commit/a1e9b6e74d9a56f8db7e170f1394d9a954ca295c294ca73d9246b21e0448e6b0)

Nope. 1100 lines of bytecode rolling probably isn't worth salvaging to teach how the new bytecode. Rather than build up intermediate representations I'd prefer to generate straight into an rt.mod.newfunc()

If the for loop variables aren't kept on stack, instead moved into some implicit locals, then there's no need to generate pops before returns, as every statement will begin with an empty stack. I'd like to come up with an efficient representation of scopes, one that doesn't involve so many linear scans. Will probably need to still do two pass for free variables. Learn these lessons a second time

openEtG's preact branch has been pushed live; going to let it settle for bugs before rewriting the in-match ui. So this weekend seems the weekend to rewrite bc.js

Considered going straight for bootstrapping by implementing bc.js rewrite in Lua. Unfortuanately to the generated bytecode into the wasm binary would involves pushing the text into JS to lex, ideally passing tokens to an ast.lua. It's tempting, the tooling effort to get it into the build system is probably miniscule to the effort of everything else involved

## c7

*2017-10-12* · https://www.patreon.com/serprex/posts/c7-14840675

So my lexer [failed on newlines](https://github.com/serprex/luwa/commit/f7b31b4b08bfff35df0b7d2ec45fa49e4de50f84274d87dd10788423c137cf9b)

Thankfully node can now run [tests](https://github.com/serprex/luwa/commit/00b0f420c8d8cdbb12e9d644535c2966f971b88d9a61cbd62eb37881d9d29f29)

Tests failing on travis-ci because I haven't had the motivation to figure out how to teach travis to download lua5.3 in order to build rt.wasm

So got [main.js](https://github.com/serprex/luwa/commit/20d5b8012ec6534cfd98e95e7ad634df8c77c1667567f6b5fb156a497c96e12a) working too. Also started on trying to add travis fixes but never checked to see how to progress further

I sketched ast.lua awhile back but it's totally broken so it wasn't checked in. But since [rt/lex is now referencing the lexer portion of luart](https://github.com/serprex/luwa/commit/b06c6f2297612515200c21933ed12f50d3f7807041246b4c8949400d631079c8) might as well show what's behind the curtain (actual referencing happened in [a second commit](https://github.com/serprex/luwa/commit/d1af853782d8122e2ad34881406337f6c97768a33a538b48fda6ab7c31639568))

So these changes got me to testing rt/lex a bit more.. [& fixing the inevitable issues](https://github.com/serprex/luwa/commit/f5205a4b466f4fec8cbcada6889754fd0ac458e05d953995edde93dfc5ebf585)

escpaed

[This commit message really expresses myself](https://github.com/serprex/luwa/commit/29519d7bee01acbb258839f5a204652d365c3f6021911a4ead80d25d966653f1)

[Oops](https://github.com/serprex/luwa/commit/e06bafe389bdb74063c5657e8faab47e63c61ade2dc2221640615088b159f5b4)

So started on that whole [bootstrapping pipeline](https://github.com/serprex/luwa/commit/bfc1a24df4a77437d13833542a121a391fd970b2c59bf9baa78a6fd09b002954) I outlined previously

I spent hours reading in disbelief about Lua's require being relative to the working directory rather than the file being executed. Also [translated ast.js into ast.lua](https://github.com/serprex/luwa/commit/36db235a2744a79484b31f1b3bc5cb9e9493891e55b404bc1a2c5032c5062382) because I'ven't an issue with the AST structure. Considered taking a dive into earley parsing since a friend recently showed me some [toy early parser he wrote in python](https://github.com/natebuhar/earley.py)

ast.lua wasn't working so I started [optimizing it](https://github.com/serprex/luwa/commit/649641b02f1621cf4b32ce19566d2f0b3fd186fdd5256e9f28f1984b87d299e1) because make it fast & then make it work

[Turns out ast.lua was fine, the issue was rt/lex. It's always rt/lex](https://github.com/serprex/luwa/commit/f5953f23e0e0182d732595d21fff01b1a28465cabd5ee35444466e3efdf2cf9a)

[Identifier lookup](https://github.com/serprex/luwa/commit/f463583899a717edd61d81c513103a0e759764c3e3e3fb9df5dce46057c4d8ac) wasn't working right so I started optimizing that too

Then I actually f[ixed identifier lookup](https://github.com/serprex/luwa/commit/a37fc9d6f4279f86cdaa04c388d161b9b8817d81e5f70e0d1668d3bc04fdc6cc)

[References to \_ENV & self were being nulled](https://github.com/serprex/luwa/commit/412a89fd9818782d7c207715da3de051ef5718618d486fd4670d0934b63edf96) when lexing api.lua

[Improve rt/make](https://github.com/serprex/luwa/commit/32390bcd5c4d563d41b50d3b8dcef63550a7d959ed84ba16ddc066318bf40854) in regards to features of wasm I don't use

[utf8 validate wasm strings](https://github.com/serprex/luwa/commit/013c69d7d648bf460dbddeb84c845b41019fc3b19152e737e177f423742a07d4)

& finally start on [luart/bcgen](https://github.com/serprex/luwa/commit/7c141b196b1d98d8f892e06d7d72acc194ab7b6d10c9fd3759ef2e167ac63e1c)

I'd like to avoid repeating mistakes of bc.js. Specifically the whole name scoping is a mess there. Ideally I'd have some straight forward constant-time lookup datastructure to handle scope assignments & goto scoping conflict error checking would just fall out in a snap. I probably need to devise that mechanism on paper first. Unfortunately I'm again ill, alcoholism takes its toll, & winter depression has me feeling drained of energy, as demonstrated by how long I've taken to write up this summary of development over the past couple weeks

To oblivion & back, as they say

## e0

*2017-11-06* · https://www.patreon.com/serprex/posts/e0-15234780

Finished conversion of oetg to preact this weekend. So that can't help me procrastinate so much now

Frustrated because I sought to bring about a better design but I'm ending up with a mostly 1:1 js:lua translation. Some differences where I thought I could escape, but the way forward dwindled & now it's just a wart

I don't want a cfg

Scoping gets screwed up because it's referencing token indices despite self & \_ENV not having an index. I should drop this wannabe zero copy AST silliness, the index doesn't beat a tokenid+optionalint by much. Index does help for if I wanted to produce error messages by tracking them back to a line/col

Also considering if I should be reviewing how I'm generating the AST. It's structure could be fine tuned some, if I applied a bit more control over it. Not like the combinators have the desired long term perf characteristics. Maybe I should push for a serialized ast, implement in in wasm

Lua's syntax comes off as straight forward so it's tempting to skip desugaring. But-- so patreon's editor gets messed up by tildes. Anyways 'function x:f(y) return self end' -\> 'function x.f(self, y) return self end' -\> 'x.f = function(self, y) return self end'. Ideally codegen would only have to handle the last case

On the other end I'm weighing if I really want to push for an SSA bytecode. But that's out of my depth, floundering on a shillelagh sought to be a raft. Maybe. Keep that out of mind, empty head floating amongst the waves

## f3

*2017-11-25* · https://www.patreon.com/serprex/posts/f3-15538357

So I think the last time I posted we were about [here](https://github.com/serprex/luwa/commit/8f4f23705a2554cf59545ff9bdd06daa560c6deb794b00583075840585f36d07) 

The commits that follow dig into codegen. Eventually deciding to test this code. Proceed to produce fixes rather than just throwing more logs on the fire. Includes some ast issues

Been a bit lethargic while going through a break up. So that happened

Only fell into a [drawling commit message](https://github.com/serprex/luwa/commit/574c863913867a1f15337b89d2298d1757586f5fe7aaf8ef7b85bca4af778760) once

I'm liking how names are being resolved. It's the one thing I did get to actually improve upon relative to bc.js. Still need to work out how I'm going to take the free variable dependency graph & produce code that passes such into closures, even when the intermediate function doesn't reference the free variable. Implicit usage, maybe invoke usename on all the free variables after scoping a funcbody. Main pain point is also going to be generation of hidden variables for for loops. bc.js got away with leaving that info on the stack, but I want every statement to end with an empty stack

Scoping system made labelck pretty straight forward, so that was nice

Codegen also needs to implement return-- have to push that down the tree so that tailcalls happen

Finally [indexing-from-1 is terrible](https://github.com/serprex/luwa/commit/292d0781f303da4003ecbc962c6292f2d99941d855922836d1143ac894cef250). Great having to sprinkle random +1-1s everywhere

## fc

*2017-12-04* · https://www.patreon.com/serprex/posts/fc-15696095

[Multiple return values](https://github.com/serprex/luwa/commit/b6acc8ee88f75676a8b94cf20576e5669b36c55eb5a4edde5a7e5bcc6399dddc) from a tail call bit me, don't know how that random yield-nil got there, could git blame for it, there's enough blame in the world, more off-by-1, multiple return was producing nil pushes

Getting ready to [drain the swamp](https://github.com/serprex/luwa/commit/d30f1c67549b149d8b1068da752d2850b341be8c431a0f6b60859e69378be3ac) 

Got a little scared that my scoping was hitting some wrinkle that'd turn out to be a fundamental flaw, [but nope](https://github.com/serprex/luwa/commit/6afdfa3ddbe6070910fdf28235887324c8cfb06650a9ba8962666cd439099d51) 

Had to play around with some pretty silly lines of code in the REPL to figure out Lua's [table semantics](https://github.com/serprex/luwa/commit/a37c344549bf483927b10c3adf1dc329c0b4b0cadf01b1f35ae228a12c997f3c) ({1,2,\[3\]=4,5,6} == {1,2,5,6}) but it all kind of makes sense when you start to consider the expressions listed along with a function call to occur together. I should check the order of evaluation tho

Finally sat down & accepted that I am indeed going to repeat the [large set of many different kinds of call & multival opcodes](https://github.com/serprex/luwa/commit/b8890c6497a74c7e2443428f74fd1f18f93420b492e1b8922a61769f5c132cca). It's just necessary if I want the interpreter to ellide a copy to the stack while being resumable. So I [flailed about](https://github.com/serprex/luwa/commit/7ab339fcbe93a123b09dce433eca756b351f8d5e86ffb269d15eabcdc7e9ff0c) trying to [flesh](https://github.com/serprex/luwa/commit/8c7fc338387eae0131d0544db6488247da81a6d09ba00f4bbd57a99dcecb9940) those out

Realized I'd hit that point. The point where I turn back towards actually [bootstrapping](https://github.com/serprex/luwa/commit/7d6df364bf730df06a53d083df00c5ce19bfe2275ecf1cf3919e6c7d40fa5307) the output of this all. Which pretty quickly started getting [snagged](https://github.com/serprex/luwa/commit/1de16e13fa3567b56907690565c95bd4efd0f5e605de4c416be213a0b9506c09) on my various mistakes from having spent the past long while not really testing anything. Also it seems Lua doesn't like code to have [more than 255 arguments in a function call](https://github.com/serprex/luwa/commit/3ae1f314f64c4fbbe79f27679bfc422cbefb856eaf6768594d4dab27cd822fce). I took especially long finding the [GmpGt typo](https://github.com/serprex/luwa/commit/598d6a7a4b5d7decff17168abca847423d49c3695820411dfd0f3f87e4260e5e)

I was pretty excited about getting bootstrapping working. Almost made a post, something simple, like 'it works'. Decide to treat myself to [obliterating the old JS code](https://github.com/serprex/luwa/commit/daefee085bc643f3f6d424b275476b01ad5110f379414a29d39496148a4f8933)

Realized that the bootstrapping [required rt.wasm to build rt.wasm](https://github.com/serprex/luwa/commit/430851fadec9d53dfdc998535c8f78efe2d6a5877b4c4fa7de25ed7b5f24ace0), which is conveniently in .gitignore. Follow up sought to [reduce recompiling](https://github.com/serprex/luwa/commit/3ca0d3f29040852757dd5e86fe13f4eebc0d182b68c7bcd5fbdafb5913b2673a) bootstrap

Replace shell portion of bootstrap to happen in Lua through [popen](https://github.com/serprex/luwa/commit/f361a8bf6e0fc9a6e0b5554093e5a8a34812030f8ce5cfbac8fcbac424705313). Less piping makes for easier print-debugging

Implemented the [simpler instructions](https://github.com/serprex/luwa/commit/89af454e97e6d15362514e9bc98d1b40d567c02f48924cdb40aa4230f36b34e0). Hard to decide between hardcoding pointer-size in bytecode [versus](https://github.com/serprex/luwa/commit/0fd1fee1e9a6631a946815de5bf1ebf33281e070c92732ddb08e34950191a0c5) having to multiply by 4 so often. Finally put together some [code to call this prelude](https://github.com/serprex/luwa/commit/a6fc0ea48e1a113a9f0bd81f75a2ce05e26092f1d919aaebe3e52f38f4c62b24) I'd only glimpsed as being generated through hexdump. Having done that in a rush I later on returned to [get it to go](https://github.com/serprex/luwa/commit/926f66834d6837fca8c0076c2db5df3bf61c266ac8ebb6da4fd40346ee7ddf7c) so far as eval

[Proceed](https://github.com/serprex/luwa/commit/1712da6791ad554da707e69d39bba9982ce3f6c532e32fbc037292f3eaa7bc47) to [spend](https://github.com/serprex/luwa/commit/648bc563cb88b7c3de134dc62f62f58bb6c6a8b543c4d40ca826cc1c1ce56ba5) a few [days](https://github.com/serprex/luwa/commit/e88d18141793b8c731b0bf672c5ca3c585ebf40e22fd7463dddbac9dde7e3174) getting the [prelude](https://github.com/serprex/luwa/commit/46ee7c8a2d74d5586649e4bd94da1c3ab4951581c9bc9a97cf8effed5f06467d) to [execute](https://github.com/serprex/luwa/commit/0f52f239d3a4c35c516853e29b53173ca4075e3e32b55052d22d14e1f84f6f75) up to [trying](https://github.com/serprex/luwa/commit/f64540e05f713de1cff5a7f8bcabcab48259a114f6aee09eec170648bb9ed145) to [call](https://github.com/serprex/luwa/commit/bba1b99ec0b20eb7449b858c1ee0af30bdf4b2c683a8871c1a0f4e4b62dd1b9a) a [function](https://github.com/serprex/luwa/commit/b6731551981532bba6808cb637c8ec7ebac5109391aa33f0d779622ded36347c). Also read [Do Androids Dream of Electric Sheep?](https://www.goodreads.com/review/show/2202556368) 

## 109

*2017-12-17* · https://www.patreon.com/serprex/posts/109-15921493

So I started on implementing [Call](https://github.com/serprex/luwa/commit/9d2654673de9ac8a4b873f6521a02150d6e2a710a0669cb980e3be26a5de8515). Skipped handling chained call at first, but that soon [followed](https://github.com/serprex/luwa/commit/e0054cc9449553021a2f0f6d72c08d0613cde398c737a69dbd8ff3c4dc1a0863). Bit by bit I'd keep rereading this instruction, [fixing little things](https://github.com/serprex/luwa/commit/5f02976c4f110a80c0615fdae7392a62e577d8c2aa6b274882462ce280296fc1). Only writing locals/frame offsets for [first call of chain](https://github.com/serprex/luwa/commit/13a7f330f52673b0f7ae828d2942da1c68b01acb2e640ab6cc553b32cea4ae1f) as the remaining will have to be resolved in Return. Took this long to notice I wasn't having calls [start with pc at 0](https://github.com/serprex/luwa/commit/54af4d3075ddd4b109e8c7f699491188b07e2fe4dd172baa3a597ac12845196e), also made sure that this particular call should be implemented: we're calling [debug\_setmetatable('', { \_\_index = string})](https://github.com/serprex/luwa/commit/2a9c0c1acc63febc1e673c08f446b9933c7eaa3bebf301aa448c67ca5d871de9). Took a break from Call to implement [AppendVarg](https://github.com/serprex/luwa/commit/0427487fd3afcf827b00e5f950e1a65f2d2177f7fa907c939840c8124f911400). Finally got around to [writing objframe](https://github.com/serprex/luwa/commit/2727c67e915b5791f6594a46ddc018211e699d1f44e2f851bb37a82ba8838680) since it's kind of important

[Removed NIL == 0 asserts](https://github.com/serprex/luwa/commit/ad268b92c72150037eb65efaae3e31f9eaceae5eb35e0906660a3c12619d2a54). This one I'm kind of worried about wrt GC RFC. Hopefully I get to keep nil at 0 & false at 8 so that truthiness can just compare if address is greater than false. Need to have the ability for static objects to exist alongside the GCed objects. Not sure if my input on WASM would be wanted. On the one hand I'm writing a significant amount of WASM, on the other hand I'm writing some crazy hand written WASM target which isn't the intended use case compared to LLVM/emscripten. & my thoughts all unstructured, I don't know, I probably wouldn't know how to express these things. At work we're trying to have specs for product features, I tried writing a spec of what I'm working on, but it just came out as some stream of consciousness about implementation possibilities & then randomly ended at some point where I got bored enough to go back to programming

[This commit](https://github.com/serprex/luwa/commit/d235ae9586257a27641ed69a415769321581ccd43c8d4b2d5f1e17381f26a41a) was made in a flurry. Noticed some non free variables as unused locals. echoptr became useful in printing out just about anything, has been pretty useful, a whole new printf debugging experience. Included in there is stuff like \_\_index only being called if the field doesn't exist & store instructions not popping the stack

Whereas [this small commit](https://github.com/serprex/luwa/commit/797d7abb3139742f483e5d40149cf3a710f67eaeb772e3022cfd53a797a7651c) was prepared to be surgical: write out on paper what I need, review how I'm not doing that, then do that

So I turn my gaze to [Return](https://github.com/serprex/luwa/commit/3b958c2801a4cffc943fbd62221dd0a14be7c7dc612630eb351793119cd7a29d). But first [stdmath wasn't being included](https://github.com/serprex/luwa/commit/1c26ef5603fad4cf2093b5ae45220eac9dd2edb7e5939b8f6f658cc74df56dde) by accident so of course it was totally broken. [& secondly](https://github.com/serprex/luwa/commit/fd3da4223f56600fedfde142abb6b7f0834363c01028e3427b3a488322c749a0) I've been itching to fix up this scope resolution nit. & thirdly the call kept going to coroutine.create rather than debug\_setmetatable & it took me a couple days to finally figure out that [I wasn't boxing locals](https://github.com/serprex/luwa/commit/8a6f9386bd00bb4eb9e471d42dc183621d138e03ee9a1fd2cd7931fa971c021d) so the boxing instructions were being applied to nil, but of course it's no big deal to write randomly in the memory of false/true since nobody really reads that memory anyways. So I tried to [unify this boxing logic & it was broken](https://github.com/serprex/luwa/commit/8a28db3eff67e515442c8cecf07e055ac052dbeee2f8793e147b4a6cc81349a7). Because I was generating boxing instructions based on namety which creates entries for every use of a name, not just its declaration, causing \_ENV to be boxed multiple times, but came up with a nice [fix that's just linear scans](https://github.com/serprex/luwa/commit/3708446b13f906d7f4e32e0ccd678433eb4b71954248c455e20de4d54b9c1d8d). Part of what was making debugging this difficult was that [rebuilding bootrt wasn't triggering a rebuild of rt.wasm](https://github.com/serprex/luwa/commit/569de74a4253ac966c31379dfce14d6015bb1514c7ff791e0c731a8d118fee2b)

So I can get back to implementing Return now. Also read [On Unnatural Authority](https://www.goodreads.com/review/show/2196141549)

## 119

*2018-01-02* · https://www.patreon.com/serprex/posts/119-16172602

Been reading quite a bit, [The Man Who Japed](https://www.goodreads.com/review/show/2217261863), [Gone with the Wind](https://www.goodreads.com/review/show/2219832153), came out of reading *Choke* not knowing what to think, soon to be done *Confessions of a Crap Artist*, I took to trying to bring the parser/codegen into the bootstrap process in order to be able to have a working REPL, but upon hitting a memory corruption bug the lexer hits when a GC cycle triggers, I decided to focus on removing the huge reliance on global state in the assembler. I'd like to merge rt & luart so that the assembler might be fitted to be the mechanism to produce WASM at runtime. Currently is generating code for lex.wasm that produces a memory fault when creating rt.wasm. So that's been cause for the commit silence, not entirely due to [holidays](http://fiction.wikia.com/wiki/2018_walking_back_into_the_present) & bookishness

## 120

*2018-01-09* · https://www.patreon.com/serprex/posts/120-16302204

Going to start from before the last, since I skipped going over past commits last time, all strung out to dry

[Looking back now](https://github.com/serprex/luwa/commit/5da0f6f9e7cc389d7dc550a26eb58de29b130c167d8b9a846b325b2e2fc4cb2f), seeing how I just call it silly, the message rings true, but I'm looking it at it now without context. Been away from vm code for awhile now. But I recall this being a classic case of just having to sit down & do the hard word of step-by-step reasoning

Trivial [optimizations](https://github.com/serprex/luwa/commit/bd0e9165f2c3905b19e91da00df969166284214032abd1e969304341c2499f74) are always a good way to kill time. Started digging into the [edge cases of assert](https://github.com/serprex/luwa/commit/5da430f518f2553a09a46c74acbad4d08d206279aadf433ae4e60e6c1942ac76), not sure what got me reading over coroutine stuff, I was kind of tinkering with going the implement pcall on coroutines idea. [LOAD\_FUNC](https://github.com/serprex/luwa/commit/1a0bfa4692124f6e6e74d64fa1c0940f5798159800dc6099c96edec37c26c37c) & decided to not put math.deg/math.rad constants as free variables, ideally the implementation can do constant propagation

[This bug](https://github.com/serprex/luwa/commit/508fb22ace02b29722322db16620a3ead73815e4c1b6af327211eb7229adeb40) was fun. I had to work backwards, from the lexer, trying to determine why there'd be some massive constant appearing, noticing the uncanny constants being ASCIIish. Went as far as printing stuff to see that I most certainly was pushing what I thought. Ah well, need to learn bugs can appear anywhere when one decides to shave the yak

So I've got ideas on how to [implement loadstring](https://github.com/serprex/luwa/commit/abb065f69c445ec4420fbfeed5f7ddc81d9697b7694d77f3c7c9aee0ee277574). It involves shoving most of luart into prelude, thinking of making the \_luwa thing more pervasive in order to reduce the size of the wasm runtime, ie use that to expose buffer objects to implement stuff like utf8 or string functions with

[Moving bootstrapping into the compile step](https://github.com/serprex/luwa/commit/bbc2fbfdf8197b8b7764b2a60b5396755cb59bbd85bf7a214d4f0b3008adbd46) makes me want to make the parser not be super slow. Maybe I'll go back to the separate compilation of bootrt

So I started to work out how to [put the rest of luart into prelude](https://github.com/serprex/luwa/commit/00eab6febada5269c8fca772fed3f86107a8080489234cde0b26283b10bba498) without having a single file prelude, making \_luwa a special object passed to prelude as opposed to globally available

[By now README was stale](https://github.com/serprex/luwa/commit/06a6a8d644c8bb7835b7bf59c734606e1666362799c649d32fff3c2a3fa5681f)

[Parallel lexers](https://github.com/serprex/luwa/commit/499ee502f528f6dd51780bfc8d8e18f4ff34d3680034afb0f6cc05fa69cbdfed) & more cleanup. Bit moot since the lexer's plenty fast

[New lua files for bootstrap](https://github.com/serprex/luwa/commit/20c12b2bb2ce25fbc52589638034a67271c7fffe9c2aa2955c7f4a34b02cbc54) exposes edgecases, & a file with some rightward drift exposes how shallow Lua's internal limits are

& here we have [what I set to do](https://github.com/serprex/luwa/commit/84b18b5ded38af31da56d298b5e9e8d109e9d53365b7dc94ac14eeb3b0169ff0) in [the last post](https://github.com/serprex/luwa/commit/145b94f6e91c6672912cefa1824a0f76b14acbc0bf7413928b25330eac3e368e). Still poluting some stuff into global scope because I'm lazy. For a couple days I couldn't figure out what was the last thing wrong, turns out export ids were all off, so I was calling random functions, causing random errors

Sometimes I forget about [util.js](https://github.com/serprex/luwa/commit/de5132b75ffa64f7e6c14e7f8af4eb54d5c1e9b0e9dc475a09c9cc3c6d9aa56a). If I merged util.js & rt.js I could drop the dependency on mkcjs

[This bug](https://github.com/serprex/luwa/commit/a2d2e75572317f40cc160b4369dd3c118fcc44026e720f477420541e76fd9c49) took a week. Would hit it on the second gc cycle. Was combing through pushstr, doped addlxval to not touch table code, finally ended up commenting out some unbuf logic, fixed issue. Now the bug is astgen claiming a parse error

So I distract myself with [some optimization](https://github.com/serprex/luwa/commit/9d3bcf3cab7c05ce84f572d0f6423f91248be0bfa4e78aa7a8ce04516ab54121) & [fixing my optimization](https://github.com/serprex/luwa/commit/e8dfa0defd70055aafa0c4272020f623e0ac8375ba3a4782d42d6daa953d8184)

Which brings us to me deciding to share the current issue before it's been solved. I can get through astgen if I [comment the following 3 lines](https://github.com/serprex/luwa/blob/e8dfa0defd70055aafa0c4272020f623e0ac8375ba3a4782d42d6daa953d8184/luart/bcgen.lua#L239). Turns out replacing the ellipsis in emitNode with a local variable allows the code to terminate without a peep. The thing which bothers me the most is... I didn't have to comment out emitNodes, which is syntactically the same code. So I'm pretty stumped. Kind of tempted to go off & erradicate coroutines from astgen by working out closure iterators for many & seq

Anyways read [The World Jones Made](https://www.goodreads.com/review/show/2246313839) over the weekend. Feel like I could've enjoyed this good story more if I didn't get hung up on logical realism

## 121

*2018-01-10* · https://www.patreon.com/serprex/posts/121-16322450

Did some recording while [programming](https://github.com/serprex/luwa/commit/607fa0acec188d4c870d82e47609e14c8e8ad5acb2393fd08b4dbe6a12c92c04) today

[Reflected on Reflektor](https://soundcloud.com/serprex/excerptsof996dcd2769ccda6f838a25e9c57d017980e2812a) in description

Fruits of this labor: https://github.com/serprex/luwa/commit/607fa0acec188d4c870d82e47609e14c8e8ad5acb2393fd08b4dbe6a12c92c04 Listening to Reflektor on loop while debugging a lexer bug with --\[\[comments\]\] instead of digging into why bcgen won't parse, noticed since it failed if I used --\[\[comments\]\] instead of --comments while playing around with the error case, decided to pause music & record noises

![attachment](16322450.png)

## 133

*2018-01-28* · https://www.patreon.com/serprex/posts/133-16661243

Made a [program](https://github.com/serprex/luwa/commit/5113c1c6ac63604c1f3b230c2bbff770502864daeaf6b7109812006dff6d84fd) to dump lexer output. I had some inspiration to create a webui which could be used to introspect the heap, inspecting bytecode with opcodes spilling out everywhere, but I decided to stick with the echo spam I've been getting along with. Eventually

Fixed up some bugs while [optimizing](https://github.com/serprex/luwa/commit/3b82afc7f5e32e11d80a0c2533b33fa68bbf89fd2b10718da725923fb656724d) astgen's allocations & rule complexity

If you don't want to say factory just say [higher ordered](https://github.com/serprex/luwa/commit/93b3a332db32a3c525ddf9c8b42d343be9d2dc7e1b6c256fd3ac90fb81b8e8d4)

So rt.wasm build was a [simple fix](https://github.com/serprex/luwa/commit/4665bea126df44dab908deecf2be9ad2cd12d0f6feb06685d9d0dc120dfe133d), once rt.lua was succeeding I had to fix up the rest of the no-globals idea outside of bootstrap. The actual bug was needing to remove lines 74/75 in rt/util.lua

& then imports were wrong & I forgot about [Math.tan](https://github.com/serprex/luwa/commit/e357328275100b950d75f03b2f36661dc5589e4436949873e583d6c6618bd3aa)

Got to thinking about [io & debug.debug](https://github.com/serprex/luwa/commit/15166caee3da8257c72d1ae502e79f0ee16906e4530bc111dd2d987ddae3f09e). Increase memory to be 1MB by default since the initial heap is now larger than 64KB with how inefficient my lua bytecode encoding is. Need to weigh between gz encoding being for HTTP to encode & just going ahead with an lz4 decompressor in the start function

More [prelude nitpicking](https://github.com/serprex/luwa/commit/69b4dde0d79fa9576bef67a86e3116f8c51e06d3f2787f6118baf30a988d894c). Metatables can't be trusted because I have to defend against a mutable \_ENV. Also I have no idea what I'm doing with quotes. I need a Prettier-for-Lua so I can stop thinking about that kind of stuff

More [thinking about io](https://github.com/serprex/luwa/commit/a80936431dd4564b7582e94c2a3eddfc10660c2edf19c04306f9b9e9fd7e7372) means more thinking about userdata. Especially since io will behave differently based on whether it's node or browser, so it needs to be very much hooking into the JS runtime. Found out that metatables for userdata is per instance. Probably make userdata something like a table without the array part, maybe let the array part be for hidden data, or force that to be handled by the JS runtime, creating a syscall to call some table index

[debug.getregistry](https://github.com/serprex/luwa/commit/e3131d810737a673907867d6dd612dacb1703c1517285987ab47979ed29202ab)'s pretty funny. [Genesis](https://github.com/serprex/luwa/commit/b5eaeabb8be3cfe54523b11f81dbc1b8eba8bedf6a82420d3631d20d96ab806e): Get back to running prelude, messing around with how to drive the lua vm from js, moving startup code out of the start section so that the vm can be rebooted

Naming clashes & that I know I'm going to be requiring the assembler eventually for jit prompts [merging rt & luart](https://github.com/serprex/luwa/commit/6d91fda6d3da1e16ade554417762ba51bd67a46c19ca1387db67ba0c87f48d77)

More typeck [&](https://github.com/serprex/luwa/commit/2ce71b46f8f87a737595afc4ddaeddeba226fa4f06a2c4e71361b52cb0bd9144) reentrant iterative iterator code is so much more readable than recursive coroutines

[Get the little things right](https://github.com/serprex/luwa/commit/02b1592091052cd843dc9f45f2a4fd9abc0139f29542a6854dfb237b7cb5afbb). Really wish Lua was like use-strict, accessing a nil from \_ENV should throw. I know this can all be done with metatable stuff so I'm just whining

Accessing locals which are suppose to be boxed but aren't sure does cause [issues](https://github.com/serprex/luwa/commit/2d20a3518fa30c4aea548af3aacee05480c680aca207d33b132f5d9d8853c93d). TblNew code is kind of funny, from before I moved temp stack to be the same as the lua stack, right now the pains I go through with the opcodes to not spill multivals onto the stack aren't being reaped, only sown, but long term I can have functions allocate a constant sized stack frame, then reduce reloading pointer values, reduce juggling a stack pointer, move everything to explicit stack slots, register slots, it'll be a scream, for now it's a dream

Anyways from loadstring & io [come loadfile come require](https://github.com/serprex/luwa/commit/624df41377d1c408dc43258dc6d2eb073673475026e52f96ee5896ddc65b6340)

Reading over reference, seems my sanitize function is a [string.format option](https://github.com/serprex/luwa/commit/675c0b5a23d8e812fa6335b03c8a59d7a742b2ef123b0d3e8f823f2cf0ae9637)..

[Never trust \_ENV](https://github.com/serprex/luwa/commit/1e9d95be381cca967d94efdb25db0102adef9d7e484b08e103d39e420e7f592f). LoadFunc was getting all messed up by having duplicate frees all thrown on the stack, delete the old loadfile I'd written longer ago, io.type had a syscall clash, need to move syscall mapping to a module, I was copying from nil to where the frees were supposed to be on the stack, real fun

if codegen was [totally broken](https://github.com/serprex/luwa/commit/2d98302c7e1ebed81cad92906339534410f7d86cab561f939362bf9b6e026dbd). If I'd've used strings for types instead of having that mapping in ast.lua I could just do visitEmit.Block instead  of visitEmit\[ast.Block\] but even then with how often the structure is static I should do visitEmitBlock, really just yearning for sum types

Some day my [off-by-1 bug](https://github.com/serprex/luwa/commit/af983174bf7aa750afc4df95e68c4e2e74dfd981cd4ee242a630022a89d4ebce)'ll turn out to be an off-by-2 bug

Luwa has now been [run by someone besides myself](https://github.com/serprex/luwa/commit/9d0168c363b202ae8fa31829a097b757f5a36f5cec5de9304c0440e5c352472a), so hardcoded paths in the name of Arch don't fly. It took me a [few days](https://github.com/serprex/luwa/commit/8ca16669a737d206873e2ace169d31fe79009ce7f962458cf728af74ad9f47af) to merge, 13 hour shift to start the week just kept rolling, my week pretty booked, so I had to actually be told by a friend over pizza that someone had opened an issue on github

Readme still [thought make.lua was the entrypoint](https://github.com/serprex/luwa/commit/307085b2b2f7ed0caafbe6203a91d0bcd8c93cb45602024b3c051c512559ba06). & of course I've never had to pull from the remote so I had to [merge again](https://github.com/serprex/luwa/commit/8ca16669a737d206873e2ace169d31fe79009ce7f962458cf728af74ad9f47af)

Was wondering why JifNot was hitting unreachable when it clearly doesn't unreachable.. but oh [fallthrough](https://github.com/serprex/luwa/commit/ae6bfb66836d2b60a3829203afa7deec22e9177d6c4fd5176cd388542542f385). Settled down to continue going over call logic, spotting that comments lie, & shifts are important. Part of what makes me usually avoid comments, I've worked in code bases where one essentially is playing a game of knights & knaves

Turns out [tostring](https://github.com/serprex/luwa/commit/372026d906445c2b020b95aa64e63251080193c73bba539c1d5cf19ccd708451) can be almost entirely defined by prelude. Feel a bit guilty using +'' to stringify

Anonymous locals [remove GetMeth](https://github.com/serprex/luwa/commit/4343b46eb9a6fb540b722e538c4adce0d4f3c0be848be463b73835fc6f0139c5), want a tight instruction set, it's bad enough having bcgen dealing with syntactic sugar which astgen doesn't strip out, but by time that hits vm it should be gone. Good [blog post by wingo](https://wingolog.org/archives/2018/01/17/instruction-explosion-in-guile) got me thinking about [choosing both](https://news.ycombinator.com/item?id=16171106) where I'd essentially create templates of the HIR with MIR, then GetMeth would perhaps make sense, it kind of leans on thoughts about nanopass compilers, where you slowly JIT your way through these passes, since any pass you can attach an interpreter can start there instead of doing the remaining passes, only need to keep passing on hot code, had started on thinking on what instructions I'd want for Luwa, most complicated bit is metatable logic, type dispatch of operators, callstack juggling. How does microcode deal with multiple values? Ended up setting the idea down

So there I was stuck staring at call being kind-of broken until I finally noticed it was only breaking down once we got to the stackframe thinking there were locals & not just frees or params, so [fixed](https://github.com/serprex/luwa/commit/2337b9e44e58f8bf46db3b2cc7e5fe75e4edce5f8c0f91d3134b19c17bdb91ec). Now we get as far as making a call, but it crashes, because at that point we've actually gone as far as doing a return, so must be smashing the stack somehow

The fact that emscripten too is having to put the C stack in WASM memory has me a little worried. Sure, you don't have ROP, but we're going to see what happens when C undefined behavior has sensitive data get left in the heap or someplace & some clientside thing gets a read on that data. We'll see how far people go with trusting clientside, with having it do heavylifting, data manipulation. In the end it can never be trusted

Read [The Penultimate Truth](https://www.goodreads.com/review/show/2252613546) pretty quickly, then spent a whole ten days to get through [The End of The World News](https://www.goodreads.com/review/show/2259619753), mix of maybe phasing out of intent reading, the prose didn't make for light reading, & being busy. Now have a pad of paper to write down words I don't know so that I might expand my vocabulary. Includes words I recognize, might even understand in the context of the sentence, but which I wouldn't be able to pull out & use in a new context. Like candor. I know what it is to speak with candor, but what does it mean to walk into a room with candor?

## 149

*2018-02-19* · https://www.patreon.com/serprex/posts/149-17078805

tmw you fix bugs, but [nothing changed](https://github.com/serprex/luwa/commit/c56b3af52711b25a1c49ed5d92cf0f4ca234695f652e22b6a74e9334d015a4ec) 

Improve printing, use memcpy, so many [things to fix](https://github.com/serprex/luwa/commit/6ce5bff768126419354f0a245ec71db2c2736f0075f2b7f39fd4c682182d084e) 

Keep trying to [dig deeper](https://github.com/serprex/luwa/commit/f90b7f6952a206a95e047fe93ecf26c30bb3892ab58891327250f0cfe945fb7e), trying to figure out what's happening

[Here](https://github.com/serprex/luwa/commit/a4128cec126965e8e3fee41f52b4f6b1a1ae42e65808a42163ecb4f090d5e4f9) we break through to pairs. No longer does the stack pointer exponentially run off

Fix [codegen & prelude](https://github.com/serprex/luwa/commit/41276ec1cad1e320e5797189c6df0deb2e78496eab6bb699e534bfec4f098785). Issues pop out from anywhere

[rawget/rawset](https://github.com/serprex/luwa/commit/2c5acd467fac3e6ce2ac99188c4f794879774be40ac64fb00f858ca1616931c7) are pretty straightforward. As are some other [syscalls](https://github.com/serprex/luwa/commit/20bf07bb012c78c64aef1db5a563419ab41501d36926aab4cb5a3cf1e403deba)

Fix an [astgen regression](https://github.com/serprex/luwa/commit/438ca879f495628069b6d1fa63a61df2462466c0a5c4f6d3557aec4bb78a7f9b) 

So was wondering why code that shouldn't be executing was executing, was digging into the instructions, but nope, silly me, [I mixed up the definition of TRUE & FALSE](https://github.com/serprex/luwa/commit/1530e81f8e8f32d9bf4a0e4dafcb501a28a1fc3a69394d00c24472f7d6a4c4d5). Just don't expect things to get this far with such a fundamental misconception

Turns out nodejs has [readline](https://github.com/serprex/luwa/commit/889779c3c2171b836a27c99a7bc8453335eeeac00a40f6082d44f0f99c5f0236) in stdlib

[std.next](https://github.com/serprex/luwa/commit/a526e593c85d7d472a2399dd589b8f04ff57476c2018fd7c7eeaa21fc64a0725). I was wondering how REPL was being reached when it should be complaining about next being nil, but since I got to the REPL I started fixing up [the REPL code](https://github.com/serprex/luwa/commit/483b96b2347f85fa4261b46d7c719effe73215ed46110283a5e4be478d6394d7), having prelude deal with [2-parameter tonumber](https://github.com/serprex/luwa/commit/e92cd45fb1a9d3f9a347c15d45d3d54c1e19a5a71dfcfecefa8fea63445f13e7), oh next being nil was fine because [for-loop codegen was totally bonkers](https://github.com/serprex/luwa/commit/62fff86097d71f3b16552237e107c5a4e760d508381f019005035024693fe1a1). [Oops](https://github.com/serprex/luwa/commit/3e2fdcc939f5de602a3956639c507248ad8512083bf8ceee67e2a12a8d06d88a). It's amusing how much more complicated counting-fors are than generic-fors. Could definitely use specialized codegen for constant steps. So anyways [+ & don't copy out of bounds stack](https://github.com/serprex/luwa/commit/d429cfaa40f54001500df32595543a28b76006d324b04e4d6165cc91e965ac35). Sometimes I [mess up my left & right](https://github.com/serprex/luwa/commit/4b94fb874246f5475a5f6ccbb49a4f43e47412f5b53ec70ef518a65cdcbee487)

[\_VERSION depends on package.json](https://github.com/serprex/luwa/commit/f3ea3f39483d117fb7c7cbbcf2513c748ece0cf0e5cd5a55a5947539760feafc)

For some reason tblget is failing to work on \_ENV for load, echoing seems to show it's there, testing tblset/tblget is working alright when reusing a string, so something's pretty wrong with hashing & string identity stuff. Need to look into that. Was hoping to this weekend, but instead of doing that & reading *Left Hand of Darkness*, I spent 35 hours at the office this weekend & am going in tomorrow despite it being a statutory holiday

## 156

*2018-03-04* · https://www.patreon.com/serprex/posts/156-17361417

So [equality was broken](https://github.com/serprex/luwa/commit/929cdabc8fe43eb0c662b4648cbb3a906916cd76d4a0934972e25774ecd47995). First I thought it was hashing different strings differently because maybe I wasn't properly zero padding. Then I thought the equality was broken. Finally I found that switch needed to fill in the gaps. Essentially the issue is the switch table will have 1, 2, 5 & then \#scopes is 2 so it compiles but we ignore the 5

[nil is a boolean](https://github.com/serprex/luwa/commit/229f3b39732340778719d869cced678ce4ba79a2742bc16355f5e23b49c16881). Trits are for kids

[tmpclear](https://github.com/serprex/luwa/commit/bf738742d9997d5f0a1b543bfd9c1158e1cc4d698d63c51315a2d08e09570e9a) so that WebAssembly instances aren't one-shot

prelude stdin/stdout [juggling fixes](https://github.com/serprex/luwa/commit/482189c731b89d8e62eb5e8383475870a9334a6fc4396889b5531beed4adefc8)

This [should](https://github.com/serprex/luwa/commit/67311337c3afd720770107e098323283f54f4eaecdf729e9964d2fb589388a46), but it doesn't. Just making (function(a) end)() put nil in a. Wrote a note at midnight reminding myself to [fix](https://github.com/serprex/luwa/commit/09e9eddbf884f129cb4b14c3d805a20104a9b079c6862a38219e55c180d285a4) after realizing before bed

& [little rt.js check](https://github.com/serprex/luwa/commit/12d0031a5bf1bfb1c95b72d747885469b7bac518aad3100c274c162e0962ef44) let's us see that we're getting as far as returning from loadstring, though it's returning too soon

What I'm really wanting to write about is currently some code that's not quite ready to commit: rewrite of astgen.lua

So currently it works by being a bunch of nested iterators. & this is slow. Especially for parsing astgen for some reason. I feel I've hit a perf wall for this approach. But I do like how astgen specifies Lua's grammar. So I've been thinking of how to make things faster with tables, because apparently fast parsers use tables, & it seems that when one is able to break a problem down to a series of table lookups they'll be at a pretty ideal performance situation

So I started thinking I want to get rid of backtracking by parsing all the options at the same time. Because that's how regex DFAs are cool. But then I began to get an intuition for this pumping lemma thing, & so even if I make my tables recursive I'd still need an infinitely large graph. Oh right, also, there's semantic discord where instead of having one big 2D table I'm actually encoding a graph with Lua tables. What I really want is to be able to have each step be a single table lookup per token, because if you dig down into any of the parser combinators they all boil down to wanting a specific token to continue

So now I'm visualizing this infinitely large graph & I'm wishing I was in Haskell, where the lines between datastructure & control flow blur. But I'mn't, but lazy evaluation is just a lazy man's implicit thunk. So I spent a few hours randomly messing around with where to thunk things in order to stop stack overflows from happening. & it seems to be working now. Perf is only slightly better than iterators. It was a lot slower before I added a bit of memoization. But I'm okay with minor perf, it's terser code, no more closure iterators, has room to grow. Didn't have to touch the grammar specification besides deciding to revert ofs back to of. Need to update it to actually generate an AST since right now it's just returning yes/no on whether the tokens parse

Anyways one thing I did was print out at each step how many possible parses there are. Usually it doesn't often get much past a dozen, but in the AST grammar section where I've got a bunch of long function calls to function calls, it ends up in the thousands. So that's why astgen takes half a minute to parse. I should go see how fast some LPEG Lua parser is on astgen

If I was less stubborn I'd just make parsing the bootstrap happen as a separate build artifact, but parsing 5 files shouldn't be slow, & I want to keep things well designed for bootstrap code being in the runtime

## 161

*2018-03-13* · https://www.patreon.com/serprex/posts/161-17524824

So lazily generating a graph which represents in spirit every possible lua ast doesn't work out so well. Did post a [draft](https://github.com/serprex/luwa/blob/master/rt/astgen2.lua) after pivoting on AST gen & having to dig into vim undo more than I like. Massive slow downs from generating AST nodes, since we're generating the AST for every potential branch, while also allocating lots for the slice of the graph that's being considered

So instead the focus is to come up with a finite pushdown automata. Kind of twiddling around with how to deal with of having to tag \_which\_ type it is, so like (token)\>-\>(STACKOP, tag, graph)

I need to keep the token as the sole key in order to keep merging these lookups into a single table sane. STACKOP is a predicate which is either true, POPx, or PUSHx. POPx requires the top of stack be x, otherwise it doesn't match. PUSHx sets top of stack

See how it goes

## \`\`-\`\`\`

*2018-03-23* · https://www.patreon.com/serprex/posts/17724710

Realized my idea would be labelled 'Deterministic Infinite Automata'

Been trying to think in terms of pushdown automata. Trying to think. Mind's vaporous

Don't know if title will be broken, apparently Patreon doesn't like tildes

The exponential possible states is because it's impossible to tell a function call from a variable assignment without infinite lookahead. f(x) vs f(x)\[1\] = 2

Citation: http://lua-users.org/lists/lua-l/2011-10/msg00426.html

So everytime a funccall is parsed currently it first thinks it might be a variable but then it isn't

Need to consider how one might pivot without reparsing prefix/suffix/call portion. Feels like something mutable, which doesn't play nice with my grow-an-immutable-ast techniques

## 1d0

*2018-04-09* · https://www.patreon.com/serprex/posts/1d0-18064139

So LR really looked like what I was thinking of. Building up what might be a function call or a variable, & only attaching it at the end. Which would mean the children can exist before the parents, so the immutable inversion would follow the natural hierarchy

So I started trying to work that out before deciding to suck it up & not yak shave. I pulled down [LuLPeg](https://github.com/pygy/LuLPeg) & started experimenting

Happened to commit some transient files, like [astgen2](https://github.com/serprex/luwa/commit/d0535da333b0a91872fa392d952f233fdd1e56342e72993f681ecedfc1f36e19) which was my infinite automaton idea

LPEG stuff ended up under [astgen3](https://github.com/serprex/luwa/commit/a24015a6193b247bec359ea6dee12c3be4efd08a5a1811e4d6ca429b42324077) while changing astgen2 to generate an AST AST which I was thinking how to compile into a pushdown automaton. Was dragging my feet on LR because that means making things be left recursive rather than right recursive, & I wasn't sure how to toggle around on unary parsing there

Then I found out [LPeg doesn't do backtracking](https://github.com/serprex/luwa/commit/242e65e39227914555957a155c61542c0d88231ca32d1e85167eaac9aa7d1df6). Thought all I'd need to do was [this](https://github.com/serprex/luwa/commit/c77a058e407d2f770fcafb3d9b3433d2fa935689a380953b64590f4f7a284933), where I make sure only-name doesn't prefix-intercept indexing, & suffix rules are split into Call-ending & Index-ending variants. The last one impacts codegen quite a bit since it makes Suffix in the AST a linked list rather than a flat array

So figuring that was settled I settled in on updating [bcgen](https://github.com/serprex/luwa/commit/561a093e0fa9f1fdce920953d087fe69fb0cba211bf0df183dd54f1b7494f91f). Only place parent references are used in bcgen is for [checking if a label is at the end of a block](https://github.com/serprex/luwa/commit/09814ab7f68e4f7cbd6466d3d43dc4ac71d3add295a336177594b8a27ce506c9). Nice extra: no longer generate AST nodes for semicolons. LPeg's no-capture-means-match-text was annoying, wish I could have two combinators to decide that, '/ 0' didn't even fix, had to resort to Cc()

[Suffix handling was really broken](https://github.com/serprex/luwa/commit/cb8385886dbf10de85e931839c8ab6dc1c0954c258163238d7a8f61dca2db653). So at this point astgen could compile but prelude couldn't, nor could lulpeg. Fixing prelude was pretty quick but [lulpeg made for a good test case](https://github.com/serprex/luwa/commit/2490f5eca924a81fb29aeef5d5352cae016105c3005ab3acd1f1a11223201473), finding a bcgen bug that existed from before this astgen revamp

I was somewhat interested in how my astgen would perform if I updated it to meet LPeg's greedy ways, but didn't. Build now takes 10s on my system

Time's been additionally taken up learning Latin, reading the bible, finished Psalms, 88 was my favorite, & learning bass. My left index finger has a pain now, might be from gripping neck too tightly while also trying to teach it to reach. Finished my personal project to reach soundcloud's 3 hour limit with *[Entropy](https://soundcloud.com/serprex/entropy)*

## 1d4

*2018-04-13* · https://www.patreon.com/serprex/posts/1d4-18149720

So LuLPeg outputs

Lua code to parse grammar

Infinite bootstrap

Need to either precompile

Or LPEG in WASM

## 1e5

*2018-04-30* · https://www.patreon.com/serprex/posts/1e5-18490937

So my off hours time has become pretty invested in [openEtG](https://github.com/serprex/openEtG/commits/master?before=45e3a8e474fce54882c8a299a9244861788d6e53+35). Reviving communities is work

Spent this evening looking at what it takes to have LuLPeg print out codegen. Less work is converting the code to not generate lua code, instead use loops in closures. So started doing that but 'lua ../scripts/pack.lua \> ../lulpeg.lua' is throwing "lua: ./compiler.lua:36: pattern expected" so I'll have to keep slogging away

## 1f2

*2018-05-12* · https://www.patreon.com/serprex/posts/1f2-18761427

[Dropped LuLPeg](https://github.com/serprex/luwa/commit/bf2cfcd3811fa6c14eb5f205898c288d8296dd679f88ef75b09879ef6b41a804). Spent 4 hours debugging past midnight because at the top of o's closure definition I had 'local res = {}' causing the parsing to pretty much be working except that there were somehow a bunch of nils in the result

So I think this marks completion of the Lua Lua parser subproject. Can get back to debugging the vm

In actuality this new parser comes off as really simple computationally. Tempting to move it into wasm like the lexer. Will resist the urge for now

## 207

*2018-06-02* · https://www.patreon.com/serprex/posts/207-19190383

Started back on specifying opcodes with microcode. WASM isn't a suitable IR: it doesn't abstract the object model, the heap constraints of the GC. Most complicated instruction sketched so far is LoadFunc, need to dig into the metatable opcodes, & ofc that smorgasbord that's call/append/return ops

## 3 tracks in 2 minutes

*2018-08-18* · https://www.patreon.com/serprex/posts/3-tracks-in-2-20838420

Feel like a snail protruding its eyes out, breaking out of that shell I'd been hiding in programming all day, like this space I consume can be explored now. The unobserved life is not worth living? No, the unobserved life is living

Attachment: [3track.ogg](20838420.ogg)

## 5ffc3678e8fd9cf8b4570120cee7c212b0848c0e

*2018-09-25* · https://www.patreon.com/serprex/posts/5ffc3678e8fd9cf8-21624035

Been awhile since reviewing commits, been awhile since really working on things, doing the former should help with the latter, oetg dev is winding down since it seems there isn't tangible interest in polishing the UI, so maybe this winter seeping in will bring me to program Luwa rather than play Starcraft. Very low energy day at work today, slept for an hour & a half, weird half dreams of half dreams

Anyways, [cleaned up](https://github.com/serprex/luwa/commit/79236022138efb5a8f88c1ad462e66ea02d5f994c509e19f164c908e1307dc16) after LuLpeg's dependency creep

[Nitpicking callee/caller stuff](https://github.com/serprex/luwa/commit/f219effa7fb2fc0c692a748717a301e821fd6f7966e37aadb13384126e301f5c), doesn't look that good looking back now, was probably thinking I could avoid pushing top of stack to top of stack, but nope

[Commit microbc](https://github.com/serprex/luwa/commit/2f47ff3951ed2855c001a448cfe6c610e5ae75d94e610b89d9a64a3542b17b5b), scrappiest code around. This shows attempting to write out the ASTs as a call tree, unfortunately code builders really prefer to be CFGs, I really need to think this out, part of why I'm writing this, I'm starting to think over computing reserve slots for opcodes in order to avoid allocations mid instruction. Nature of thing makes it that one can't have two objects in wasm variables & tmppush them beforehand, need to reserve before calculating those pointers

So played around with [how to handle Varg](https://github.com/serprex/luwa/commit/bc78e0b8c8ad3db57be09be622fa89585217cba427fa48f5a4fa725a435d0df4), there's an unknown here in how much I want to bake in VM semantics beyond get-the-thing ops

Some days I can only get out of bed enough to [punt](https://github.com/serprex/luwa/commit/ea5e384e558f752b312b011a53df350daffb16fd2263006fb04d0695b30d6092) myself back to sleep

Trying to play with an [unary metamethod opcode](https://github.com/serprex/luwa/commit/9f9752e36fd32098379bee0094f8602ae6aa9540bd9e6e3d7dddf450db84fe61)

Huh, was all the way back in June that I made [this transition](https://github.com/serprex/luwa/commit/a77a1b24661aca8294cd707ca94e437cee33c8d0871a44215bdf441b4add667e). Commit message says most of what I'm trying to think through still. Pretty much realized that I should try to get a similar API to my wasm code builder. Today I wrote out an observation that there's lua-bc & micro-bc & wasm-bc. micro-bc is really weird because it's the layer where Lua objects interact with wasm types, whereas wasm-bc is oblivious about Lua & lua-bc is obvlious about wasm. Hence the need to think how to represent pointer lifetimes only really becoming a programming problem with micro-bc, since lua-bc doesn't know about pointers being integers & wasm-bc has pointer correctness being a programmer problem rather than a programming problem

Took a [swing at comparions](https://github.com/serprex/luwa/commit/27ad8ef1b26495b6b391e15881281f9242ceb74d74dda00ffaa298ef037e1088) as an attempt to experiment with metaprogramming these microbc metaprograms

[Language lawyering is fun](https://github.com/serprex/luwa/commit/f1b49fdd89362e63a2d7bfdd96d358b2406099e711428246f74a7a7d6c466671)

[List out unsketched opcodes](https://github.com/serprex/luwa/commit/50252e3c7e203583360c3a738db0243793443521b6813104c17cc2749d42fa2d)

[Sketching Neg](https://github.com/serprex/luwa/commit/dd54057ada538433b8621107e94361624426a4546f0707c9142dcfba279b5a17) with thoughts on how best to express type guards. Can't think about dynamic language JITs without randomly referring to if statements as guards

Got restless with just navel gazing microcode, so started [trying to work out what microcode codegen looks like](https://github.com/serprex/luwa/commit/b6df3d761f11ad8de6ba175e120f17c54b14c2b29e4925889fac9daf5aa48757). Luda prodded me to explain my mind [drifting into that Church tarpit](https://github.com/serprex/luwa/commit/48e97c68301447028ec6d8934efb9d40c9d0aa59e2d1fbb824fc3b40e5231f3d)

I don't [really like](https://github.com/serprex/luwa/commit/092140a77a760006f738cab7c577a63df8c8bb707c2d51808a960b349e4351f1) where this codebuilder is going

When in doubt, [start reifying](https://github.com/serprex/luwa/commit/eb9fd0092d9db8da3aa2ebf72db921cfcc6ddd55233cb8a93c8a59e3b260ae7c) more things

Ideally the layout spec wouldn't be [duplicated](https://github.com/serprex/luwa/commit/4e160f7748363a8afd23a2543668c3caa3428bde4c813d55107f9d69354064fd) between microbc & alloc

[Lua 5.4](https://github.com/serprex/luwa/commit/0e67ccd6af37cebef71da543699efa896de25959947d73ab1f0092ab806d7fd6)'s a thing, only looks like the real change is 'undef'

[smtfb is based on the Lua sources](https://github.com/serprex/luwa/commit/dfa702b897187e92b6ce0aff9e8be6079b8ac887664098cdd0cd5f4283abfd7c), missed a detail, I think they're bugged, not checking for {} + "3" & using their binary helper function on unary minus

## caee4099511b135b40129ee949c518aa977d2666

*2018-12-03* · https://www.patreon.com/serprex/posts/caee4099511b135b-23083679

Making a post because I'd like to devlog my latest befunge jit, but first I'll review the sluggish past couple months. Took awhile to figure out how to post, seems Patreon's changing things again

[Binary operators](https://github.com/serprex/luwa/commit/4954929fb87a612098b385dabdd8e265c32b064f09b204ba95ee16229c7bc9bb). Pretty straight forward

[Typo fix & trying to outline more microops](https://github.com/serprex/luwa/commit/dd1feee5d324723f05b8c5cbbed49c5157a845264b22dada7d76f3bed702be59). I'm really lost on how to best reify instruction type signatures

[Microops continue, & why are loops so hard](https://github.com/serprex/luwa/commit/e09827a4f4e625e6bda209b81b821ed19c904d3d34cb2bafcdc5d82b93b66230) 

[BNot sketch](https://github.com/serprex/luwa/commit/144d61c14b4f0c5724c1c08fb64013ec8bfa55e43ab21e83c227f2c43a0d25ec) 

[This one](https://github.com/serprex/luwa/commit/fc74b618d885171e95792bd8517c0bcfc0410ec3e003f4357b808d64bcd6c89c)'s commit message is a pretty good explanation of what's causing things to circle back to being an AST. Unfortunately my motivation has tapered off to continue the push on this. Thankfully people have stopped donating to this project; I'm really just using this as a place to sometimes make devlogs. This project really lost steam over the past year

Part of that has to do with me realizing that I need to reorient myself to not tie personal worth to side projects. I shouldn't feel like succeeding in a side project validates my value. I also got to focussing on leetcode.com in the latter part of November, practicing the awfully named pattern called dynamic programming

Then a couple days ago I saw *[Toy language JIT using Cranelift](https://www.reddit.com/r/rust/comments/a1aa8i/toy_language_jit_using_cranelift/)*, so I'm throwing together a Befunge JIT '[barfs](https://github.com/serprex/Befunge/tree/master/barfs)' using Cranelift now. Fun to get back to my roots. Had to dig around for awhile to find an [outline of Cranelift's instructions](https://github.com/CraneStation/cranelift/blob/077f0e4794ea115341fce052713a6fc61ed7a474/lib/codegen/meta-python/base/instructions.py)
