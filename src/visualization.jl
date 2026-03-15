using GLMakie
using Dates
using Printf

"""
    run_demo(; latitude, longitude, date, nu, nv)

Launch the interactive solar shading visualizer.

Controls
--------
- **Hour slider** : drag to move the sun through the day
- Panel surface   : green = lit, red = shaded (per-vertex interpolated)
- Shading loss    : displayed as a percentage above the slider

Keyword arguments
-----------------
| kwarg       | default          | description                          |
|-------------|-----------------|--------------------------------------|
| `latitude`  | 52.0            | Observer latitude (°N)               |
| `longitude` | 4.5             | Observer longitude (°E)              |
| `date`      | Date(2026,6,21) | Date used for the solar arc          |
| `nu`        | 20              | Sample grid width  (per panel)       |
| `nv`        | 32              | Sample grid height (per panel)       |
"""
function run_demo(;
    latitude  = 52.0,
    longitude = 4.5,
    date      = Date(2026, 12, 21),  # winter solstice: low sun → visible tree shadow
    nu        = 20,
    nv        = 32,
)
    # ------------------------------------------------------------------ #
    # Scene geometry
    # ------------------------------------------------------------------ #
    house_mesh               = build_house()
    panel_meshes, panel_ctrs = build_panels()
    trunk_mesh, canopy_mesh  = build_tree()

    # Obstacle BVH (tree blocks the sun)
    obstacle_bvh = build_obstacle_bvh([trunk_mesh, canopy_mesh])

    # ------------------------------------------------------------------ #
    # Per-panel shading grids
    # One subdivided mesh + vertex list per panel
    # ------------------------------------------------------------------ #
    grid_meshes   = GeometryBasics.Mesh[]
    grid_vertices = Vector{Point3f}[]   # per-panel vertex arrays

    for ctr in panel_ctrs
        gm, verts = build_panel_grid(ctr, 1.0f0, 1.6f0; nu, nv)
        push!(grid_meshes,   gm)
        push!(grid_vertices, verts)
    end

    # Flat concatenation for a single batch shadow test
    all_vertices = reduce(vcat, grid_vertices)

    # One Float32 color observable per panel (0 = lit, 1 = shaded)
    panel_color_obs = [Observable(zeros(Float32, length(v))) for v in grid_vertices]

    # ------------------------------------------------------------------ #
    # Other observables
    # ------------------------------------------------------------------ #
    sun_orbit_r = 20f0  # radius at which the sun sphere orbits the scene

    loss_obs   = Observable("Shading loss: 0.0 %")
    sun_pos_obs = Observable(Point3f(0, -sun_orbit_r, 3))   # initial (south, low)

    function update!(h)
        dt    = DateTime(date) + Minute(round(Int, h * 60))
        s_dir = sun_direction(latitude, longitude, dt)

        is_shaded = compute_shading(all_vertices, s_dir, obstacle_bvh)
        loss_pct  = shading_loss(is_shaded) * 100
        loss_obs[] = @sprintf("Shading loss: %.1f %%", loss_pct)

        # Distribute per-panel vertex colors
        offset = 0
        for (i, verts) in enumerate(grid_vertices)
            n = length(verts)
            panel_color_obs[i][] = Float32.(is_shaded[offset+1 : offset+n])
            offset += n
        end

        # Move sun sphere along its orbit
        orbit_dir     = s_dir == Vec3f(0, 0, 0) ? Vec3f(0, 0, -1f0) : s_dir
        sun_pos_obs[] = Point3f(0, 0, 0) + sun_orbit_r * orbit_dir
    end

    update!(10.0)  # initialise at 10 AM — partial tree shadow visible

    # ------------------------------------------------------------------ #
    # Figure layout
    # ------------------------------------------------------------------ #
    fig = Figure(size = (1300, 850))

    ax3 = Axis3(
        fig[1, 1];
        aspect    = :data,
        title     = "Solar Shading — Interactive Demo",
        xlabel    = "East (m)",
        ylabel    = "North (m)",
        zlabel    = "Height (m)",
        azimuth   = -2π / 3,   # SW of scene → looking at south-facing panels
        elevation = 0.3,       # ~17° above horizon so panels fill the view
    )

    # House
    mesh!(ax3, house_mesh; color = (:slategray, 0.55))

    # Tree
    mesh!(ax3, trunk_mesh;  color = :saddlebrown)
    mesh!(ax3, canopy_mesh; color = (:darkgreen, 0.75))

    # Shaded panel surfaces — per-vertex float color, green→red
    for (gm, col_obs) in zip(grid_meshes, panel_color_obs)
        mesh!(ax3, gm;
            color      = col_obs,
            colormap   = [:lime, :crimson],
            colorrange = (0f0, 1f0),
        )
    end

    # Thin wireframe border around each panel for definition
    for m in panel_meshes
        wireframe!(ax3, m; color = :royalblue, linewidth = 1.5)
    end

    # Sun sphere — orbits the scene at SUN_ORBIT_R in the sun direction
    sun_marker = GeometryBasics.mesh(Tesselation(Sphere(Point3f(0f0), 1f0), 24))
    meshscatter!(
        ax3,
        @lift([$sun_pos_obs]);
        marker     = sun_marker,
        markersize = 1.8f0,
        color      = :yellow,
    )

    # ------------------------------------------------------------------ #
    # Controls
    # ------------------------------------------------------------------ #
    ctrl = fig[2, 1] = GridLayout()

    Label(ctrl[1, 1], "Hour of day:"; tellwidth = false)
    sl = Slider(ctrl[1, 2], range = 8:0.25:16, startvalue = 10, width = 600)
    Label(ctrl[1, 3], @lift(@sprintf("%.2f h", $(sl.value))); tellwidth = false)

    Label(ctrl[2, 1:3], loss_obs; fontsize = 16, color = :black)

    on(sl.value) do h
        update!(h)
    end
    update!(sl.value[])  # sync initial state to slider start

    rowsize!(fig.layout, 1, Relative(0.88))
    display(fig)
    return fig
end
