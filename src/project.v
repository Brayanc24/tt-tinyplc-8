`default_nettype none

// TinyPLC-8: conveyor motor controller for Tiny Tapeout SKY130.
// ui_in[0] START, [1] STOP, [2] EMERGENCY, [3] PART_SENSOR,
// ui_in[4] LIMIT_FWD, [5] LIMIT_REV, [6] AUTO_MODE, [7] CLEAR_FAULT.
// uio_in[0] REVERSE_COMMAND, uio_in[1] OVERLOAD.
// uo_out[0] PWM, [1] DIRECTION, [2] BRAKE, [3] RUN,
// uo_out[4] FAULT, [5] READY, [6] SENSOR_ACTIVE, [7] AUTO_ACTIVE.

module tt_um_brayanc24_tinyplc8 (
    input  wire [7:0] ui_in,
    output wire [7:0] uo_out,
    input  wire [7:0] uio_in,
    output wire [7:0] uio_out,
    output wire [7:0] uio_oe,
    input  wire       ena,
    input  wire       clk,
    input  wire       rst_n
);

    localparam ST_IDLE  = 3'd0;
    localparam ST_FWD   = 3'd1;
    localparam ST_REV   = 3'd2;
    localparam ST_BRAKE = 3'd3;
    localparam ST_FAULT = 3'd4;

    wire start_cmd   = ui_in[0];
    wire stop_cmd    = ui_in[1];
    wire emergency   = ui_in[2];
    wire part_seen   = ui_in[3];
    wire limit_fwd   = ui_in[4];
    wire limit_rev   = ui_in[5];
    wire auto_mode   = ui_in[6];
    wire clear_fault = ui_in[7];
    wire reverse_cmd = uio_in[0];
    wire overload    = uio_in[1];

    reg [2:0] state;
    reg [2:0] brake_count;
    reg       reverse_after_brake;
    reg [7:0] pwm_count;

    wire safety_fault = emergency || overload || (limit_fwd && limit_rev);
    wire running = (state == ST_FWD) || (state == ST_REV);
    wire direction = (state == ST_FWD);
    wire brake = (state == ST_BRAKE) || (state == ST_FAULT);

    // 75% duty cycle. At 25 MHz this is approximately 97.7 kHz.
    wire pwm_active = running && (pwm_count < 8'd192);

    assign uo_out[0] = pwm_active;
    assign uo_out[1] = direction;
    assign uo_out[2] = brake;
    assign uo_out[3] = running;
    assign uo_out[4] = (state == ST_FAULT);
    assign uo_out[5] = (state == ST_IDLE);
    assign uo_out[6] = part_seen;
    assign uo_out[7] = auto_mode;

    assign uio_out = 8'b0;
    assign uio_oe  = 8'b0;

    wire unused_ok = &{ena, uio_in[7:2], clk, rst_n, 1'b0};

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= ST_IDLE;
            brake_count <= 3'd0;
            reverse_after_brake <= 1'b0;
            pwm_count <= 8'd0;
        end else begin
            pwm_count <= pwm_count + 8'd1;

            if (safety_fault && (state != ST_FAULT)) begin
                state <= ST_FAULT;
                brake_count <= 3'd0;
                reverse_after_brake <= 1'b0;
            end else begin
                case (state)
                    ST_IDLE: begin
                        brake_count <= 3'd0;
                        reverse_after_brake <= 1'b0;
                        if (start_cmd && !limit_fwd && !limit_rev) begin
                            if (reverse_cmd) state <= ST_REV;
                            else state <= ST_FWD;
                        end
                    end

                    ST_FWD: begin
                        if (stop_cmd) begin
                            state <= ST_BRAKE;
                            reverse_after_brake <= 1'b0;
                            brake_count <= 3'd0;
                        end else if (limit_fwd || (auto_mode && part_seen)) begin
                            state <= ST_BRAKE;
                            reverse_after_brake <= auto_mode && part_seen;
                            brake_count <= 3'd0;
                        end
                    end

                    ST_REV: begin
                        if (stop_cmd || limit_rev) begin
                            state <= ST_BRAKE;
                            reverse_after_brake <= 1'b0;
                            brake_count <= 3'd0;
                        end
                    end

                    ST_BRAKE: begin
                        if (brake_count == 3'd5) begin
                            brake_count <= 3'd0;
                            if (reverse_after_brake && !limit_rev)
                                state <= ST_REV;
                            else
                                state <= ST_IDLE;
                            reverse_after_brake <= 1'b0;
                        end else begin
                            brake_count <= brake_count + 3'd1;
                        end
                    end

                    ST_FAULT: begin
                        if (clear_fault && !emergency && !overload) begin
                            state <= ST_IDLE;
                            brake_count <= 3'd0;
                        end
                    end

                    default: state <= ST_FAULT;
                endcase
            end
        end
    end
endmodule

`default_nettype wire
