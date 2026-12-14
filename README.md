![GitHub Release](https://img.shields.io/github/v/release/transpect/CoCoTeX?include_prereleases) ![GitHub (Pre-)Release Date](https://img.shields.io/github/release-date-pre/transpect/CoCoTeX) ![GitHub Downloads (all assets, all releases)](https://img.shields.io/github/downloads/transpect/cocotex/total)

> [!WARNING]  
> The end-user documentation (`doc/manual.pdf`) is incomplete and to
> be considered a Work in Progress!
>
> The checked-in source code documentation (`doc/cocotex.pdf`) is a
> snapshot. To generate it from your checkout, see
> [Installation from Sources](#installation-from-sources).
>
> In the `doc` folder, you also find a
> [Dante2024.pdf](https://github.com/transpect/CoCoTeX/blob/main/doc/Dante2024.pdf),
> which is the slides to a talk the main developer gave at the 2024
> Dante Frühjahrestagung in Weimar in April 2024 (German only).
>
> Please note that the main development currently happens in the ally branch. If you need up-to-date source code (that might lack up-to-date documentation though), please look there.

# CoCoTeX Kernel #

This repository contains the source files (including code
documentation) and the user manual for the CoCoTeX framework.

## What is CoCoTeX? ##

CoCoTeX is a programming framework for (Lua)LaTeX While it is intended
to be used with and has been developed parallel to le-tex's
[xerif](https://github.com/transpect/xerif), it can be used
stand-alone as a LaTeX package.

CoCoTeX is developed to "simplify" common requirements by various
publishers like complex headings, floats with more than one caption,
foreign language support, titlepages, etc. It adopts some principles
from object-oriented programming like inheritance, mixins, and
overloading of functionalities.

## Installation ##

## Installation of Release Versions ##

Simply copy the `cocotex.dtx` and `cocotex.ins` from the
`releases/current` folder to your local project directory and run

	latex cocotex.ins

this will unpack the necessary files.

### Co-Dependencies ###

You need the following **additional** items to run certain CoCoTeX modules:
* `coco-scripts.sty` requires
  [xerif-fonts](https://subversion.le-tex.de/common/xerif-fonts/). Copy
  or sym-link the whole folder as `fonts` inside your project
  directory
* `coco-accessibility.sty` requires the lua files from the `ltpdfa`
  package (pre-alpha version inside the `externals/ltpdfa/`
  folder). Copy or sym-link the contents of the folder to your project
  directory, which should now contain both a `suppl` and `ltpdfa`
  folder and a `env.sh` file.  Source the `env.sh` to tell LuaLaTeX
  where the `.lua` files are located.
* **Recommended:** Copy or symlink the `htmltabs.sty` (working
  pre-alpha version inside the `externals/htmltabs` folder) to your
  project directory, if you want to use tables with a html-like
  syntax.

If you use all externals, your project directory should look something
like this:

```
<your_project_dir>
  ├─ <your_main>.tex
  ├─ cocotex.cls
  ├─ coco-kernel.sty
  ├─ coco-common.sty
  ├─ ... (further CoCoTeX modules)
  ├─ env.sh
  ├─ htmltabs.sty
  ├─ fonts
      ├─ Noto
      └─ Junicode
  ├─ ltpdfa
      ├─ ltpdfa.sty
      ├─ ltpdfa.lua
      └─ ...
  └─ suppl
      ├─ cmyk.icc
      └─ ...
```

## Installation from Sources ##

If you want to use the included `build.sh` bash script (recommended),
you need Ruby, at least version 3.1!

Clone the git Repository:

	git clone https://github.com/transpect/CoCoTeX.git

copy the `source.sh.example` as `source.sh` and adjust the environment
variables to your liking. Then, run

	./build.sh

This script creates a temporary folder `temp`, merges the `.dtx` files
in the `src` directory into a single `temp/cocotex.dtx`, and runs the
installation script. The resulting .sty, .cls, and lua files are
stored inside the `build` folder.

The generated `cocotex.cls` requires `kvoptions-patch` only on LaTeX
formats older than `2020/10/01`.

The float module emits one destination per numbered float or subfloat, using
a CoCoTeX namespace independent of native table and figure counter values.
Destinations, labels and list writes are composed together and attached to
rendered material. For nonfloating longtables without a top caption, they
follow the initial page-break decision and precede the first header. Each label
and list entry uses its float or subfloat destination. Temporary list-writing
definitions are scoped separately from content rendering. Caption measurement suppresses metadata emission.
Placement and table page-breaking properties remain the responsibility of the
consuming style.

To check generation and float behavior, install Ruby/Bundler, TeX Live
(`texlive-latex-extra` on Debian/Ubuntu), Python with `pypdf`, then run:

```sh
bash lib/install/check-docstrip.sh
```

This uses the normal `build.sh` Ruby/DocStrip path twice and checks the exact
13-file output set, bytes and repeated-generation modes. The digest contract
in `lib/install/generated.sha256` preserves the installed startup class and
float correction; its other eleven outputs match the original 0.4.0 runtime
at `transpect/xerif-latex` commit `ed41b568accfed686f30d3e0d83324e59c0235f9`.
The class retains the previously maintained startup fix. The float digest
`d38b4122248ed2487d176221d19428e517e84066dfe1ca8f3cc858d134bd8588`
records the historical installed correction, independently of this generator.
The current float digest includes the source-owned expansion that binds metadata
to a longtable after its initial page-break decision; it therefore differs from
that historical baseline. It also excludes metadata from discarded caption
measurements and separates CoCoTeX destinations from native counter names.
The other twelve output digests remain unchanged.

The synthetic source test loads the generated packages and checks PDF links,
first-page labels and list entries, three 80-row multipage tables, caption sides,
floating and nonfloating objects, top and bottom subcaptions without an outer
top caption, ordinary shared longtable counters, unnumbered and unlisted controls.
Near-full-page bottom-caption tables must move
their first headers and rows to the next page, taking destinations and page
records with them in both modern and simulated fallback branches.
Its forced fallback branch runs on modern hyperref; it is not proof of compatibility with a historical engine or package.
Consumer rendering and helper-bundle preservation require separate integration
checks. Set `COCOTEX_TEST_OUTPUT` to a new absolute directory to retain all
artifacts, including failed runs. For an offline check with cached gems, set
`COCOTEX_BUNDLE_LOCAL=1`. No consumer runtime or helper files are
replaced by this source check.

Generated-file source-distribution notices remain in force; reproducible bytes
do not resolve downstream distribution or modified-file naming terms.

Run

	./build.sh doc

to create the User Manual and the source code documentation, or

	./build.sh doc man
	./build.sh doc source

to create either separately.


## Usage ##

Once the cls, sty and lua files have been unpacked and stored in a
location usable by LaTeX, the framework's modules can be used with

	\usepackage{coco-<module>}

If you want to utilize all (non-experimental) modules, you can use the included document class:

	\documentclass[pubtype=<publication_type>]{cocotex}

to set the underlying document class. Valid values `<publication_type>` for are:
* `article` for single articles (this uses LaTeX's standard `article` class).
* `mono` for books where all parts are written by the same author(s),
* `collection`, for books where parts are written by different authors, or
* `journal`, for a collection of articles.

The latter three types use LaTeX's standard `book` document class.

For further information, read the [End-User
manual](https://github.com/transpect/CoCoTeX/blob/main/doc/manual.pdf)
or look into the manual's source files (inside the
[lib/manual/](https://github.com/transpect/CoCoTeX/tree/main/lib/manual)
folder) and its main style file
([cocotex-doc.sty](https://github.com/transpect/CoCoTeX/blob/main/lib/manual/cocotex-doc.sty)).

# LICENSE #

BSD 2-Clause License

Copyright (c) 2022–2024, le-tex.de
All rights reserved.

Redistribution and use in source and binary forms, with or without
modification, are permitted provided that the following conditions are met:

1. Redistributions of source code must retain the above copyright notice, this
   list of conditions and the following disclaimer.

2. Redistributions in binary form must reproduce the above copyright notice,
   this list of conditions and the following disclaimer in the documentation
   and/or other materials provided with the distribution.

THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS"
AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE
DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR CONTRIBUTORS BE LIABLE
FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL
DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR
SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER
CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY,
OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE
OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
