# noonoo-crush

Use the [noonoo](https://github.com/nixpt/noonoo) HTML/CSS rendering
engine from [Crush](https://github.com/nixpt/crush-ast) programs:
DOM tree, paint commands, accessibility tree, and SVG, by driving
the noonoo CLI through `process.exec`.

Status: **v0.1.0 prototype**. This is a CLI bridge, not an engine
embedding. The endgame is a `noonoo.*` host capability in
crush-lang-sdk beside `caison.parse`; this capsule proves the API
shape from pure Crush today.

## Requirements

- Crush 0.13.0 (`crush-run` with the `--process` grant).
- A `noonoo` binary. There is no prebuilt noonoo release yet:
  build [nixpt/noonoo](https://github.com/nixpt/noonoo) and either
  put `noonoo` on PATH or pass its path via `opts` / `--bin`.
- A POSIX `sh` (see "How it works").

## Library

Every function takes `(html, opts)`; `opts` is `null` or a map that
may carry `"bin"` (path to the noonoo binary, default `"noonoo"`
from PATH). Failures return an `"error: ..."` string.

```crush
import noonoo { noonoo_tree, noonoo_paint, noonoo_svg, noonoo_version }

fn main() {
    let opts = {"bin": "/path/to/noonoo"}
    let tree = noonoo_tree("<div><p>hi</p></div>", opts)
    // tree["kind"] == "document"; element nodes carry
    // {kind, name, attrs, children}, text nodes {kind, text}.
    print(tree["kind"])

    let ops = noonoo_paint("<p style='color:red'>hi</p>", opts)
    // ops is a list of paint commands, e.g.
    // {op: "draw-text", text: "hi", x: 8.0, y: 20.8,
    //  font_size: 16.0, color: "#ff0000"}
    print(len(ops))

    print(noonoo_svg("<p>hi</p>", opts))     // SVG document string
    print(noonoo_version(opts))              // "noonoo 0.21.0"
}
```

Also `noonoo_a11y(html, opts)` for the accessibility tree.

Run it with the one capability this capsule needs:

```sh
crush-run run --process -L src your_program.crush
```

## CLI

```sh
printf '<p>hi</p>' | crush-run run --process -L src src/cli.crush -- \
    svg --bin /path/to/noonoo
# <svg xmlns="http://www.w3.org/2000/svg" ...><text ...>hi</text></svg>
```

Subcommands: `tree`, `paint`, `a11y`, `svg` (HTML on stdin),
`version`. Exit 0 on success, 1 on error.

## How it works

`process.exec` cannot feed a child's stdin on Crush 0.13.0 (it is
null; the opts/env form exists on crush-ast main, not in 0.13.0),
so the HTML travels as a positional parameter to a fixed shell
line:

```sh
sh -c 'printf %s "$1" | "$2" --tree -' sh <html> <bin>
```

User markup is only ever an argv value, never interpolated into
the shell string: `$(...)`, backticks, and semicolons in the HTML
render as literal text (pinned by a test). The costs are the OS
argv size limit (about 128 KiB for a single argument on Linux) and
one subprocess per call. No temp files, no fs capability.

Capability: exactly `process.exec`. Note that `crush-pkg check`
warns the declared capability is "never used" — its analysis is
entry-file only and library functions are unreachable from the
entry, the same artifact runes-crush documents. The declaration is
truthful; consumers need `--process`.

## Tests

```sh
bash run-tests.sh            # NOONOO_BIN=/path/to/noonoo to override
```

Capability audit (exactly `--process`), a crush-test suite against
a real noonoo binary (tree walk, paint ops, a11y, SVG, version,
bad-binary errors, shell-metacharacter literalness), CLI checks,
and `crush-pkg check`. The gate refuses to pass without a binary.

## License

MIT OR Apache-2.0.
