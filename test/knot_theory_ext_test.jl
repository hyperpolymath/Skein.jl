# SPDX-License-Identifier: MPL-2.0
# Owner: Jonathan D.A. Jewell <j.d.a.jewell@open.ac.uk>

using Test
using Skein
using KnotTheory

@testset "KnotTheory extension integration" begin
    @testset "PlanarDiagram storage caches KnotTheory invariants" begin
        db = SkeinDB(":memory:")
        pd = trefoil().pd

        id = store!(db, "kt_trefoil_pd", pd)
        @test id isa String

        record = fetch_knot(db, "kt_trefoil_pd")
        @test !isnothing(record)
        @test record.diagram_format == "pd"
        @test !isnothing(record.pd_code)
        @test !isnothing(record.canonical_diagram)
        @test !isnothing(record.alexander_polynomial)
        @test !isnothing(record.jones_polynomial)
        @test record.crossing_number == length(pd.crossings)
        @test record.writhe == sum(c.sign for c in pd.crossings)
        @test record.determinant == KnotTheory.determinant(pd)
        @test record.signature == KnotTheory.signature(pd)

        # Indexed invariant filters should resolve this record quickly.
        @test length(query(db, determinant = record.determinant)) >= 1
        @test length(query(db, signature = record.signature)) >= 1
        @test length(query(db, alexander_polynomial = record.alexander_polynomial)) >= 1
        @test length(query(db, jones_polynomial = record.jones_polynomial)) >= 1
        @test length(query(db, diagram_format = "pd")) == 1

        close(db)
    end

    @testset "KnotTheory 2 trefoil values are pinned" begin
        db = SkeinDB(":memory:")
        store!(db, "kt_trefoil_values", trefoil().pd)
        record = fetch_knot(db, "kt_trefoil_values")
        @test record.determinant == 3
        @test record.signature == -2
        @test record.alexander_polynomial == "-1:1,0:-1,1:1"
        @test record.jones_polynomial == "4:1,12:1,16:-1"
        close(db)
    end

    @testset "PD records from older KnotTheory are flagged" begin
        mktempdir() do dir
            path = joinpath(dir, "versions.db")
            db = SkeinDB(path)
            store!(db, "current", trefoil().pd)
            store!(db, "unversioned", trefoil().pd)
            store!(db, "old", trefoil().pd)
            store!(db, "gauss", Skein.GaussCode([1, -2, 3, -1, 2, -3]))
            @test fetch_knot(db, "current").metadata["knottheory_version"] ==
                  string(pkgversion(KnotTheory))
            @test isempty(stale_pd_records(db))

            # What a record looks like when written before versions were kept,
            # and one that names a 1.x version.
            Skein.DBInterface.execute(db.conn,
                "DELETE FROM knot_metadata WHERE key = 'knottheory_version' AND knot_id = ?",
                [fetch_knot(db, "unversioned").id])
            update_metadata!(db, "old", Dict("knottheory_version" => "1.0.1"))

            @test stale_pd_records(db) == ["old", "unversioned"]
            @test is_stale_pd(fetch_knot(db, "old"))
            @test is_stale_pd(fetch_knot(db, "unversioned"))
            @test !is_stale_pd(fetch_knot(db, "current"))
            @test !is_stale_pd(fetch_knot(db, "gauss"))
            @test_logs (:warn, r"predates KnotTheory") to_planardiagram(fetch_knot(db, "old"))
            @test_logs to_planardiagram(fetch_knot(db, "current"))
            close(db)

            for readonly in (false, true)
                reopened = @test_logs (:warn, r"^2 PD record") SkeinDB(path; readonly = readonly)
                close(reopened)
            end
        end
    end

    @testset "Round-trip PlanarDiagram and Knot through Skein" begin
        db = SkeinDB(":memory:")

        k = figure_eight()
        store!(db, "kt_fig8", k)
        record = fetch_knot(db, "kt_fig8")
        @test !isnothing(record)

        pd2 = to_planardiagram(record)
        k2 = to_knot(record)

        @test length(pd2.crossings) == length(k.pd.crossings)
        @test KnotTheory.determinant(pd2) == KnotTheory.determinant(k.pd)
        @test KnotTheory.signature(pd2) == KnotTheory.signature(k.pd)
        @test KnotTheory.crossing_number(k2) == KnotTheory.crossing_number(k)
        @test KnotTheory.writhe(k2) == KnotTheory.writhe(k)

        close(db)
    end

    @testset "Gauss fallback remains available" begin
        db = SkeinDB(":memory:")
        # Both `using Skein` and `using KnotTheory` export a `GaussCode`
        # type, so the bare name is ambiguous in this file. The Skein
        # storage API (`store!`/`SkeinDB`) operates on `Skein.GaussCode`,
        # so qualify it explicitly.
        g = Skein.GaussCode([1, -2, 3, -1, 2, -3])
        store!(db, "gauss_trefoil", g)
        record = fetch_knot(db, "gauss_trefoil")
        @test !isnothing(record)
        @test record.diagram_format == "gauss"
        @test isnothing(record.pd_code)
        @test isnothing(record.alexander_polynomial)
        close(db)
    end
end
