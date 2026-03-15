using GeometryBasics
using SolarPosition
using Dates

"""
    sun_direction(lat, lon, dt::DateTime) -> Vec3f

Unit vector pointing **toward** the sun in a local Cartesian frame
(x = East, y = North, z = Up). Returns a zero vector when the sun is
below the horizon.
"""
function sun_direction(lat, lon, dt::DateTime)
    pos = solar_position(Observer(Float64(lat), Float64(lon)), dt)
    pos.elevation <= 0 && return Vec3f(0, 0, 0)

    az = deg2rad(pos.azimuth)   # clockwise from North
    el = deg2rad(pos.elevation)

    # Spherical → Cartesian (azimuth clockwise from North)
    return Vec3f(
        cos(el) * sin(az),  # East
        cos(el) * cos(az),  # North
        sin(el),            # Up
    )
end

"""
    sun_above_horizon(lat, lon, dt) -> Bool
"""
sun_above_horizon(lat, lon, dt::DateTime) =
    solar_position(Observer(Float64(lat), Float64(lon)), dt).elevation > 0
