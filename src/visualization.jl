using GLMakie
using Dates
using Printf

"""
    run_demo(; latitude, longitude, date, nu, nv, width, height)

Launch the interactive solar shading visualizer.

Layout
------
- **Left**  : interactive 3-D scene (pan / zoom / rotate); panels coloured green→red by shading
- **Right** : CPU ray-traced rendered image with hard sun shadows

Controls
--------
- **Hour slider** : drag to move the sun through the day
- Shading loss    : displayed as a percentage above the slider
"""
function run_demo(;
    latitude  = 52.0,
    longitude = 4.5,
    date      = Date(2026, 12, 21),
    nu            = 20,
    nv            = 32,
    width         = 640,
    height        = 400,
    show_raytraced = false,
)
    # ------------------------------------------------------------------ #
    # Scene geometry
    # ------------------------------------------------------------------ #
    house_mesh               = build_house()
    panel_meshes, panel_ctrs = build_panels()
    trunk_mesh, canopy_mesh  = build_tree()

    obstacle_bvh = build_obstacle_bvh([trunk_mesh, canopy_mesh])

    grid_meshes   = GeometryBasics.Mesh[]
    grid_vertices = Vector{Point3f}[]
    for ctr in panel_ctrs
        gm, verts = build_panel_grid(ctr, 1.0f0, 1.6f0; nu, nv)
        push!(grid_meshes,   gm)
        push!(grid_vertices, verts)
    end
    all_vertices = reduce(vcat, grid_vertices)

    panel_color_obs = [Observable(zeros(Float32, length(v))) for v in grid_vertices]

    # ------------------------------------------------------------------ #
    # Render scene (built only when ray-traced view is enabled)
    # ------------------------------------------------------------------ #
    if show_raytraced
        bvh, materials = build_render_scene()
        cam            = default_camera()
        sky_color      = RGBf(0.53f0, 0.73f0, 0.94f0)
        img_obs        = Observable(fill(sky_color, width, height))
    end

    # ------------------------------------------------------------------ #
    # Shared observables
    # ------------------------------------------------------------------ #
    sun_orbit_r = 20f0
    loss_obs    = Observable("Shading loss: 0.0 %")
    sun_pos_obs = Observable(Point3f(0, -sun_orbit_r, 3))

    # ------------------------------------------------------------------ #
    # Figure layout
    # ------------------------------------------------------------------ #
    fig = Figure(size = show_raytraced ? (1400, 600) : (750, 600))

    # --- Left: interactive 3-D scene ---
    ax3 = LScene(fig[1, 1]; scenekw = (backgroundcolor = :white,))

    mesh!(ax3, house_mesh; color = (:slategray, 0.55))
    mesh!(ax3, trunk_mesh;  color = :saddlebrown)
    mesh!(ax3, canopy_mesh; color = (:darkgreen, 0.75))

    for (gm, col_obs) in zip(grid_meshes, panel_color_obs)
        mesh!(ax3, gm;
            color      = col_obs,
            colormap   = [:lime, :crimson],
            colorrange = (0f0, 1f0),
        )
    end
    for m in panel_meshes
        wireframe!(ax3, m; color = :royalblue, linewidth = 1.5)
    end

    sun_marker = GeometryBasics.mesh(Tesselation(Sphere(Point3f(0f0), 1f0), 24))
    meshscatter!(
        ax3,
        @lift([$sun_pos_obs]);
        marker     = sun_marker,
        markersize = 1.8f0,
        color      = :yellow,
    )

    # --- Right: ray-traced image (optional) ---
    if show_raytraced
        ax2 = Axis(fig[1, 2]; title = "Ray-Traced View", aspect = DataAspect())
        hidedecorations!(ax2)
        image!(ax2, img_obs)
    end

    # ------------------------------------------------------------------ #
    # Controls
    # ------------------------------------------------------------------ #
    ctrl = fig[2, show_raytraced ? (1:2) : 1] = GridLayout()

    Label(ctrl[1, 1], "Hour of day:"; tellwidth = false)
    sl = Slider(ctrl[1, 2], range = 8:0.25:16, startvalue = 10, width = 700)
    Label(ctrl[1, 3], @lift(@sprintf("%.2f h", $(sl.value))); tellwidth = false)

    Label(ctrl[2, 1:3], loss_obs; fontsize = 16, color = :black)

    function update_3d!(h)
        dt    = DateTime(date) + Minute(round(Int, h * 60))
        s_dir = sun_direction(latitude, longitude, dt)

        is_shaded = compute_shading(all_vertices, s_dir, obstacle_bvh)
        loss_obs[] = @sprintf("Shading loss: %.1f %%", shading_loss(is_shaded) * 100)

        offset = 0
        for (i, verts) in enumerate(grid_vertices)
            n = length(verts)
            panel_color_obs[i][] = Float32.(is_shaded[offset+1 : offset+n])
            offset += n
        end

        orbit_dir     = s_dir == Vec3f(0, 0, 0) ? Vec3f(0, 0, -1f0) : s_dir
        sun_pos_obs[] = Point3f(0, 0, 0) + sun_orbit_r * orbit_dir
        return s_dir
    end

    rendering = Ref(false)
    on(sl.value) do h
        s_dir = update_3d!(h)

        if show_raytraced
            rendering[] && return
            rendering[] = true
            Threads.@spawn begin
                ctx = RenderContext(
                    s_dir,
                    RGBf(1.00f0, 0.95f0, 0.88f0),
                    1.20f0,
                    materials,
                    0.12f0,
                )
                img_obs[] = render_scene(bvh, ctx, cam; width, height, sky_color)
                rendering[] = false
            end
        end
    end

    update_3d!(sl.value[])

    rowsize!(fig.layout, 1, Relative(0.88))
    show_raytraced && colsize!(fig.layout, 1, Relative(0.5))
    display(fig)
    return fig
end
