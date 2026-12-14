#import "Basic";
#import "Window_Creation";
#import "Input";
#import "Simp";
#import "Math";
#import "Extensions/Linear";
#import "Extensions/Time";

Player :: struct {
    pos: Vector2;
    size: Vector2;
    dir: Vector2 = .{ 0, 1 };
    velocity: float32;
    angular_velocity: float32;
}

Settings :: struct {
    acceleration: float32 = 25;
    deacceleration: float32 = 50;
    max_speed: float32 = 50;
    max_angular_velocity: float32 = PI / 8;
    angular_acceleration: float32 = PI / 8;
    angular_deacceleration: float32 = PI / 4;
}

get_rotated_vertices :: (origin: Vector2, size: Vector2, angle: float32) -> Vector2, Vector2, Vector2, Vector2 {
    c := cos(angle);
    s := sin(angle);

    p0 := Vector2.{-size.x / 2.0,  size.y / 2.0 };
    p1 := Vector2.{ size.x / 2.0,  size.y / 2.0 };
    p2 := Vector2.{ size.x / 2.0, -size.y / 2.0 };
    p3 := Vector2.{-size.x / 2.0, -size.y / 2.0 };

    r0 := origin + Vector2.{ p0.x * c - p0.y * s, p0.x * s + p0.y * c };
    r1 := origin + Vector2.{ p1.x * c - p1.y * s, p1.x * s + p1.y * c };
    r2 := origin + Vector2.{ p2.x * c - p2.y * s, p2.x * s + p2.y * c };
    r3 := origin + Vector2.{ p3.x * c - p3.y * s, p3.x * s + p3.y * c };

    return r0, r1, r2, r3;
}

// TODO: 2 arenas
main :: () {
    window := create_window(800, 600, "hello");
    set_render_target(window);

    font := load_font("", "Roboto-Regular.ttf", 28);

    player_texture: Texture;
    player: Player = .{ pos = .{100, 100}, size = .{-1, 100}, velocity = 0 };
    settings: Settings;

    if !texture_load_from_file(*player_texture, "kenney_piratepack/PNG/Retina/Ships/ship (1).png", srgb = true, build_mipmaps = false)
    {
        return;
    }

    player.size.x = player.size.y * player_texture.width / player_texture.height; // size is driven by height

    assert(window != WT.INVALID_WINDOW);

    // ================
    curr_timestamp, error := timestamp_now();
    curr_time: float64 = curr_timestamp.seconds + curr_timestamp.nanoseconds / 1000000000.0; // in seconds
    last_time: float64 = 0;
    delta_time: float64 = 0;
    // ================

    while true 
    {
        // ================
        curr_timestamp, error = timestamp_now();
        curr_time = curr_timestamp.seconds + curr_timestamp.nanoseconds / 1000000000.0; // in seconds
        delta_time = curr_time - last_time;
        last_time = curr_time;
        // ================

        update_window_events();
        
        for events_this_frame 
        {
            if it.type == .QUIT
            {
                return;
            }
        }
                
        if input_button_states[Key_Code.ARROW_UP] & .DOWN || input_button_states[#char "W"] & .DOWN
        {
            player.velocity += settings.acceleration * cast(float32) delta_time;
            if (player.velocity > settings.max_speed)
            {
                player.velocity = settings.max_speed;
            }
        }
        else if input_button_states[Key_Code.ARROW_DOWN] & .DOWN || input_button_states[#char "S"] & .DOWN
        {
            player.velocity -= settings.acceleration * cast(float32) delta_time;
            if (player.velocity < -settings.max_speed)
            {
                player.velocity = -settings.max_speed;
            }
        }
        else
        {
            if (player.velocity > 0)
            {
                player.velocity -= settings.deacceleration * cast(float32) delta_time;
            }
            else if (player.velocity < 0)
            {
                player.velocity += settings.deacceleration * cast(float32) delta_time;
            }

            if abs(player.velocity) < 0.1
            {
                player.velocity = 0.0;
            }
        }

        if input_button_states[Key_Code.ARROW_LEFT] & .DOWN || input_button_states[#char "A"] & .DOWN
        {
            player.angular_velocity += settings.angular_acceleration * cast(float32) delta_time;
        }
        else if input_button_states[Key_Code.ARROW_RIGHT] & .DOWN || input_button_states[#char "D"] & .DOWN
        {
            player.angular_velocity -= settings.angular_acceleration * cast(float32) delta_time;
        }
        else
        {
            if (player.angular_velocity > 0)
            {
                player.angular_velocity -= settings.angular_deacceleration * cast(float32) delta_time;
            }
            else if (player.angular_velocity < 0)
            {
                player.angular_velocity += settings.angular_deacceleration * cast(float32) delta_time;
            }

            if abs(player.angular_velocity) < 0.1
            {
                player.angular_velocity = 0.0;
            }
        }

        if (abs(player.angular_velocity) > 0)
        {
            player.dir = rotate(player.dir, player.angular_velocity * cast(float32) delta_time);
        }

        player.pos = player.pos + player.dir * player.velocity * cast(float32) delta_time;
        
        update_window(window);

        clear_render_target(0.1, 0.1, 0.15, 1);
        
        set_shader_for_images(*player_texture);

        p0, p1, p2, p3 := get_rotated_vertices(
            player.pos,
            player.size,
            to_angle(Vec2.{ player.dir.x, player.dir.y }) - PI / 2
        );

        immediate_quad(p0, p1, p2, p3, .{ 1, 1, 1, 1 });

        // **************** 
        {
            win_x, win_y, win_width, win_height, ok := get_dimensions(window, false);

            builder: String_Builder;
            print_to_builder(*builder, "x% y% w% h%", win_x, win_y, win_width, win_height);
            text_str := builder_to_string(*builder);
            defer free(text_str);

            text_padding :: 32;
            text_width := prepare_text(font, text_str);
            draw_text(font, win_width - text_padding - text_width, win_height - text_padding, text_str);
        }
        // **************** 

        // set_shader_for_color();

        // dbg_point_size :: Vector2.{8,8};
        // pos0 := player.pos - dbg_point_size / 2.0;
        // pos1 := player.pos + dbg_point_size / 2.0;
        // immediate_quad(pos0.x, pos0.y, pos1.x, pos1.y, .{ 1, 0, 0, 1 });

        swap_buffers(window);
    }
}
