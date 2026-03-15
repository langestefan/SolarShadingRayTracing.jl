module SolarShadingRayTracing

include("geometry.jl")
include("solar.jl")
include("shading.jl")
include("renderer.jl")      # defines RenderMaterial, RenderContext, Camera, render_scene, build_render_scene
include("visualization.jl")

export
    # Geometry
    build_house,
    build_ground,
    build_panels,
    build_panel_grid,
    build_tree,
    PANEL_U,
    PANEL_V,
    PANEL_NORMAL,
    ROOF_TILT_DEG,
    # Solar position
    sun_direction,
    sun_above_horizon,
    # Shading
    sample_panel,
    build_obstacle_bvh,
    compute_shading,
    shading_loss,
    # Renderer
    RenderMaterial,
    RenderContext,
    Camera,
    make_camera,
    default_camera,
    render_scene,
    build_render_scene,
    # Demo
    run_demo

end
