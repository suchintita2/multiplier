`timescale 1ns / 1ps
// ==================================================================
// 8x8 Multiplier: Dadda-first (reduce to ~5 rows) then Wallace-later
// Fully synthesizable Verilog
// ==================================================================

// ------------------------
// Full Adder
// ------------------------
module full_adder(
    input  wire a,
    input  wire b,
    input  wire cin,
    output wire sum,
    output wire cout
);
    assign {cout, sum} = a + b + cin;
endmodule

// ------------------------
// Half Adder
// ------------------------
module half_adder(
    input  wire a,
    input  wire b,
    output wire sum,
    output wire cout
);
    assign sum  = a ^ b;
    assign cout = a & b;
endmodule

// ------------------------
// 4:2 Compressor using two full adders
// ------------------------
module compressor_4_2(
    input  wire i0,
    input  wire i1,
    input  wire i2,
    input  wire i3,
    input  wire cin,    // column carry-in
    output wire sum,    // weight j
    output wire carry,  // weight j+1
    output wire cout    // ripple to next column
);
    wire s1, c1, c2;
    full_adder fa1 (.a(i0), .b(i1), .cin(i2), .sum(s1), .cout(c1));
    full_adder fa2 (.a(s1), .b(i3), .cin(cin), .sum(sum), .cout(c2));
    assign carry = c1 ^ c2;
    assign cout  = c1 & c2;
endmodule

// ------------------------
// Top-Level 8x8 Multiplier
// ------------------------
module multiplier_8x8_dadda_wallace(
    input  wire [7:0] A,
    input  wire [7:0] B,
    output wire [15:0] P
);

    // ------------------------
    // 1) Partial Products
    // ------------------------
    wire [7:0] pp [0:7]; // 8x8 partial products
    genvar r, c;
    generate
        for (r = 0; r < 8; r = r + 1) begin : GEN_PP_ROW
            for (c = 0; c < 8; c = c + 1) begin : GEN_PP_COL
                assign pp[r][c] = A[c] & B[r];
            end
        end
    endgenerate

    // ------------------------
    // 2) Align partial products into 16-bit rows
    // ------------------------
    wire [15:0] row0 = {8'b0, pp[0]} << 0;
    wire [15:0] row1 = {8'b0, pp[1]} << 1;
    wire [15:0] row2 = {8'b0, pp[2]} << 2;
    wire [15:0] row3 = {8'b0, pp[3]} << 3;
    wire [15:0] row4 = {8'b0, pp[4]} << 4;
    wire [15:0] row5 = {8'b0, pp[5]} << 5;
    wire [15:0] row6 = {8'b0, pp[6]} << 6;
    wire [15:0] row7 = {8'b0, pp[7]} << 7;

    // ------------------------
    // 3) Stage 1: Dadda-first reduction
    // Reduce rows 0..5 conservatively to ~5 rows
    // ------------------------
    wire [15:0] sA, sB, cA, cB;
    genvar j;
    generate
        for (j = 0; j < 16; j = j + 1) begin : DADDA_STAGE1
            if (j >= 2 && j <= 13) begin
                full_adder faA(.a(row0[j]), .b(row1[j]), .cin(row2[j]), .sum(sA[j]), .cout(cA[j]));
                full_adder faB(.a(row3[j]), .b(row4[j]), .cin(row5[j]), .sum(sB[j]), .cout(cB[j]));
            end else begin
                assign sA[j] = row0[j];
                assign cA[j] = 1'b0;
                assign sB[j] = row1[j];
                assign cB[j] = 1'b0;
            end
        end
    endgenerate

    wire [15:0] r6 = row6;
    wire [15:0] r7 = row7;

    // ------------------------
    // 4) Stage 2: Wallace-later reduction
    // Compress sA,sB,r6,r7 + previous carries to final two rows
    // ------------------------
    wire [15:0] sumA, carryA;
    wire [15:0] sumC, carryC;
    wire [15:0] s_final, c_final;
    wire [16:0] coutA, coutB;
    assign coutA[0] = 1'b0;
    assign coutB[0] = 1'b0;

    generate
        for (j = 0; j < 16; j = j + 1) begin : WALLACE_STAGE2
            compressor_4_2 compA (
                .i0  (sA[j]),
                .i1  (sB[j]),
                .i2  (r6[j]),
                .i3  (r7[j]),
                .cin (coutA[j]),
                .sum (sumA[j]),
                .carry(carryA[j]),
                .cout(coutA[j+1])
            );
            compressor_4_2 compB (
                .i0  ((j==0)?1'b0:cA[j-1]),
                .i1  ((j==0)?1'b0:cB[j-1]),
                .i2  (1'b0),
                .i3  (1'b0),
                .cin (coutB[j]),
                .sum (sumC[j]),
                .carry(carryC[j]),
                .cout(coutB[j+1])
            );
            compressor_4_2 compC (
                .i0  (sumA[j]),
                .i1  (sumC[j]),
                .i2  (carryA[j]),
                .i3  (carryC[j]),
                .cin (1'b0),
                .sum (s_final[j]),
                .carry(c_final[j]),
                .cout()
            );
        end
    endgenerate

    // ------------------------
    // 5) Final accumulation
    // ------------------------
    wire [16:0] wide_sum = {1'b0, s_final} + ({c_final, 1'b0});
    assign P = wide_sum[15:0];

endmodule
