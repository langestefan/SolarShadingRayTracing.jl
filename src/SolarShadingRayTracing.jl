module SolarShadingRayTracing

include("geometry.jl")
include("solar.jl")
include("shading.jl")
include("visualization.jl")

export
    # Geometry
    build_house,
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
    # Demo
    run_demo

end
