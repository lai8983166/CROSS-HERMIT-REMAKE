"""Compare the final-week ADV route using the original calendar and chapter dispatcher."""
import hashlib
import struct

from devtools.m4_original_chapters import CHAPTERS, OriginalChapters, RESOURCES, SCHOOL, SLOT, source_text

OCTOBER_SHA = "88345d2022b8400307dffde3a61fb63befdad11fb11d96baf51ae164aa448093"
SAVES = {
    "1zhoumu-quan aoyi .SAV": "e49a6ee351fa4f52a8a70fe9e9f6703d5d2a38507dbcfd39a23ac5ca4d5ef316",
    "2zhoumu-quan daoju .SAV": "912d7353c57bcc4075a9caf9a0a5afe03b5c1ca9fcc6b4a3b81359cd6da9c324",
    "earth01.SAV": "a1ae3d9f41c8f2ff9fc912bd2bdd4d72cecb163af04dddd7534e7b0086bdc796",
}


class Finale(OriginalChapters):
    def __init__(self, data, expected_sha):
        super().__init__(data, expected_sha)
        file = CHAPTERS.parent / "CH003.YBC"
        router = file.read_bytes()
        addr = RESOURCES + SLOT * len(self.data)
        self.uc.mem_map(addr, SLOT)
        self.uc.mem_write(addr, router)
        self.data["CH003"] = router
        self.text_pool["CH003"] = source_text(router)
        self.names[addr] = "CH003"
        self.addresses["CH003"] = addr

        # The preceding battle result is an explicit input. Rendering the results, applying
        # combat rewards, and the task scheduler have independent boundaries here.
        for address, pop in [(0x4bd870,0),(0x4c1350,0),(0x4d0750,0),(0x422360,4)]:
            self.install(address, lambda uc, at, size, ctx, n=pop: self.return_from(0,n))
        self.install(0x4ce210,self.request_script)
        self.install(0x439e30,self.request_state)

    def request_script(self, uc, address, size, context):
        from unicorn.x86_const import UC_X86_REG_ESP
        sp = uc.reg_read(UC_X86_REG_ESP)
        path = bytes(uc.mem_read(self.read(sp+4),64)).split(bytes(1))[0]
        self.request = (path.decode("ascii").lower().replace(chr(92),"/"),self.read(sp+8))
        self.return_from(0,8)

    def request_state(self, uc, address, size, context):
        from unicorn.x86_const import UC_X86_REG_ESP
        self.next_state = self.read(uc.reg_read(UC_X86_REG_ESP)+4)
        self.return_from(0,4)

    def reset(self, chapter, grades, ending):
        super().reset(chapter, grades, ending)
        date = struct.unpack_from("<hh", self.save, 0x1a6)
        if date == (15, 4):
            # 4C1AA0's final-week normal-result arm advances the school calendar before CH003.
            self.request = None
            self.next_state = None
            self.write(0x7f4491,0,"B")
            self.call(0x4c1aa0,0)
            if self.request != ("data/adv/dat/ch003.ybc",18) or self.next_state != 6:
                raise ValueError("original final-week result did not schedule its ending")
        if (self.read(0x7a528e,"h"),self.read(0x7a5290,"h")) != (15, 5):
            raise ValueError("ending requires final-week result or final-week school state")

    def observe(self):
        result = self.run("CH003")
        if result["chain"][:2] != ["CH003","CHAPTER097"] or len(result["chain"]) != 3:
            raise ValueError("original calendar did not select a character ending")
        lines = []
        for chapter, index in result["text"]:
            raw = self.text_pool[chapter][index].replace(bytes.fromhex("8140"),bytes.fromhex("a140"))
            lines.append([chapter.removeprefix("CHAPTER"), index, raw.decode("cp950")])
        return {"selected": result["selectors"][0][3], "chain": result["chain"], "lines": lines}


def seal(candidate):
    candidate[44:48] = bytes(4)
    struct.pack_into("<i",candidate,44,sum(b if b < 128 else b-256 for b in candidate))
    return bytes(candidate)


def controlled_spending(raw, scores):
    candidate = bytearray(raw)
    for member, score in enumerate(scores, start=1):
        struct.pack_into("<i", candidate, 0x7cf468 - SCHOOL + member * 0x124, score)
    return seal(candidate)


def purchase_sequence(raw, member, early=False):
    """Press Learn on eligible skills in descending price until this student leads."""
    from unicorn.x86_const import UC_X86_REG_EBP, UC_X86_REG_EIP
    from tools.tactics_exit_emulation import STACK

    engine = OriginalChapters(raw, hashlib.sha256(raw).hexdigest())
    engine.reset("CHAPTER097", {}, None)
    base = STACK + 0x8000
    live = 0x7e17e8 + member * 0x4a0
    steps = []
    prices = {i:engine.read(0x6c2e08+i*72,"i") for i in range(1,85)}

    def fragment(start, stop):
        engine.uc.reg_write(UC_X86_REG_EBP,base)
        engine.uc.emu_start(start,stop,count=10000)
        if engine.uc.reg_read(UC_X86_REG_EIP) != stop:
            raise RuntimeError("original purchase fragment failed to return")

    def scores():
        return [engine.read(0x7cf468+i*292,"i") for i in range(1,12)]

    for skill in sorted(prices,key=lambda i:(-prices[i],i)):
        if steps and scores().index(max(scores())) + 1 == member:
            break
        status = engine.read(live+0xb8+12*(skill-1),"B")
        if status not in (1,2,4):
            continue
        engine.call(0x4d58e0,base+0x200,member)
        if engine.read(base+0x20c,"i") <= 0 or engine.read(0x7a511c,"i") < prices[skill]:
            continue
        engine.write(base-0x38,member)
        engine.write(base-0xc,1)
        engine.write(base-0x14,1)
        engine.write(0x7d6a4c,prices[skill])
        engine.write(0x7d6a3c,skill,"h")
        # Real click/balance test, learn status, personal expenditure, level and balance writes.
        fragment(0x4af69f,0x4af6dd)
        fragment(0x4af734,0x4af787)
        engine.call(0x4d58e0,base-0x3e4,member)
        fragment(0x4af7af,0x4af7ca)
        fragment(0x4af856,0x4af869)
        for item in range(1,361):
            engine.call(0x4b5af0,live,item)
        for i in range(1,85):
            engine.call(0x4b5c90,live,i)
        steps.append({"skill":skill,"price":prices[skill],"level":engine.read(live+0x50,"B"),
                      "score":scores()[member-1],"balance":engine.read(0x7a511c,"i"),
                      "statuses":[engine.read(live+0xb8+12*j,"B") for j in range(84)],
                      "items":[engine.read(0x7aacac+2*j,"H") for j in range(360)]})
    if not steps or scores().index(max(scores()))+1 != member:
        raise ValueError("purchases did not reach requested ending")
    # Serialize the completed school transaction before entering the calendar in a fresh VM.
    candidate = bytearray(engine.uc.mem_read(SCHOOL,len(raw)))
    mirror = 0x7bc6ac - SCHOOL
    candidate[mirror:mirror + 65*0x4a0] = engine.uc.mem_read(0x7e17e8,65*0x4a0)
    candidate = seal(candidate)
    if early:
        preview = OriginalChapters(candidate,hashlib.sha256(candidate).hexdigest()).run("CHAPTER097")
        return steps, {"selected":preview["selectors"][0][3],"chain":preview["chain"]}
    return steps, Finale(candidate,hashlib.sha256(candidate).hexdigest()).observe()


def ending_cases(directory, inputs):
    cases = []
    for filename, identity in SAVES.items():
        path = inputs / filename
        raw = path.read_bytes()
        cases.append({"name":filename,"path":str(path),"sha256":identity,**Finale(raw,identity).observe()})
    source = inputs / list(SAVES)[1]
    steps, result = purchase_sequence(source.read_bytes(),7)
    cases.append({"name":"learn six skills for student 7","member":7,"path":str(source),
                  "sha256":SAVES[source.name],"purchases":steps,**result})
    # Preserve the rest of the real March school image, vary just the signed spending cells and checksum.
    for selector in range(1,12):
        scores = [int(i == selector) for i in range(1,13)]
        scores[-1] = 999
        if selector < 11:
            scores[selector] = 1  # The earlier of two equal spenders wins.
        raw = controlled_spending(source.read_bytes(),scores)
        target = directory / f"selector-{selector}.sav"
        target.write_bytes(raw)
        identity = hashlib.sha256(raw).hexdigest()
        result = Finale(raw,identity).observe()
        if result["selected"] != selector:
            raise AssertionError("unexpected original winner")
        cases.append({"name":f"controlled scores {selector}","path":str(target),"sha256":identity,**result})
    october = inputs / "school-10-1.sav"
    opening = october.read_bytes()
    if hashlib.sha256(opening).hexdigest() != OCTOBER_SHA:
        raise ValueError("unexpected October school save")
    for member in range(1,12):
        steps, result = purchase_sequence(opening,member,early=True)
        cases.append({"name":f"October purchase by member {member}","member":member,"path":str(october),
                      "sha256":OCTOBER_SHA,"purchases":steps,"selector_probe":True,**result})
    return cases
