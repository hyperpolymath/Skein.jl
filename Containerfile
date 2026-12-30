# SPDX-License-Identifier: MPL-2.0
# Verification image for the Julia package. KnotTheory.jl is pinned at source:
# it is the weakdep behind the KnotTheoryExt tests, not evidence of a shared
# database purpose between the projects.
#   podman build -t skein-check .
FROM docker.io/library/julia:1.12.6@sha256:3688355d393347055ab3fe866dbb4231e5840ab9808382618996958f6f4a2489
RUN apt-get update \
 && apt-get install -y --no-install-recommends git ca-certificates \
 && rm -rf /var/lib/apt/lists/*
WORKDIR /workspace
RUN git init KnotTheory.jl \
 && git -C KnotTheory.jl fetch --depth 1 https://github.com/hyperpolymath/KnotTheory.jl.git 4c97099438a5f1099caee5e1bf239b4af09f30d3 \
 && git -C KnotTheory.jl checkout --detach FETCH_HEAD \
 && rm KnotTheory.jl/Manifest.toml
WORKDIR /workspace/Skein.jl
COPY Project.toml ./
COPY src/ src/
COPY ext/ ext/
COPY test/ test/
RUN julia --startup-file=no --project=. -e 'using Pkg; Pkg.Registry.add("General"); Pkg.Registry.add(Pkg.RegistrySpec(url="https://github.com/hyperpolymath/julia-professional-registry.git")); Pkg.develop(path="/workspace/KnotTheory.jl"); Pkg.instantiate(); Pkg.test()'
CMD ["julia", "--startup-file=no", "--project=.", "-e", "using Skein; println(\"Skein loaded\")"]
