`timescale 1ns/1ps
module tb;
    localparam [31:0] G=32'h40000000, T=G+4096, M=T+4096;
    reg clk=0, resetn=0;
    always #5 clk=~clk;
    reg [31:0] awaddr, wdata, araddr, gpio_in=32'hfa57cafe;
    reg [2:0] awprot=5, arprot=2;
    reg [3:0] wstrb;
    reg awvalid=0,wvalid=0,arvalid=0,bready=0,rready=0;
    wire awready,wready,arready,bvalid,rvalid,irq;
    wire [1:0] bresp,rresp;
    wire [31:0] rdata,gpio_out,gpio_oe;
    soc_top dut (.*);
    integer writes=0, reads=0, transfers=0, waits=0;
    reg access_due=0;
    wire [71:0] payload={dut.paddr,dut.pwrite,dut.pwdata,dut.pstrb,dut.pprot};
    reg [71:0] saved;
    always @(posedge clk) begin
        if (!resetn) access_due <= 0;
        else begin
            if (dut.penable !== access_due) $fatal(1,"APB phase");
            if (access_due && (!dut.psel || payload !== saved)) $fatal(1,"APB changed");
            if (!dut.psel && dut.decode_error) $fatal(1,"idle decode error");
            if (dut.psel) begin
                if (dut.pprot !== (dut.pwrite ? 3'd5 : 3'd2)) $fatal(1,"PROT");
                if (!dut.pwrite && dut.pstrb !== 0) $fatal(1,"read strobe");
                if (dut.penable && dut.pready) transfers=transfers+1;
                if (dut.penable && !dut.pready) waits=waits+1;
            end
            saved <= payload;
            access_due <= dut.psel && !(dut.penable && dut.pready);
        end
    end

    // Drive only on falling edges. Sample handshakes on rising edges.
    task automatic wr(input [31:0] a,d, input [3:0] s, input [1:0] resp,
                      input integer skew, stall);
        begin
            fork
                begin
                    if (skew<0) repeat(-skew) @(negedge clk);
                    @(negedge clk); awvalid=1; awaddr=a; awprot=5;
                    do @(posedge clk); while (!awready);
                    @(negedge clk); awvalid=0; awaddr='x; awprot=0;
                end
                begin
                    if (skew>0) repeat(skew) @(negedge clk);
                    @(negedge clk); wvalid=1; wdata=d; wstrb=s;
                    do @(posedge clk); while (!wready);
                    @(negedge clk); wvalid=0; wdata='x; wstrb=0;
                end
            join
            while (!bvalid) @(negedge clk);
            repeat(stall+1) begin
                if (bvalid !== 1 || bresp !== resp) $fatal(1,"B %h got %b",a,bresp);
                @(negedge clk);
            end
            bready=1; @(negedge clk); bready=0;
            writes=writes+1;
        end
    endtask

    task automatic rd(input [31:0] a,d, input [1:0] resp, input integer stall);
        begin
            @(negedge clk); arvalid=1; araddr=a; arprot=2;
            do @(posedge clk); while (!arready);
            @(negedge clk); arvalid=0; araddr='x; arprot=0;
            while (!rvalid) @(negedge clk);
            repeat(stall+1) begin
                if (rvalid !== 1 || rresp !== resp || rdata !== d)
                    $fatal(1,"R %h got %h/%b expected %h/%b",a,rdata,rresp,d,resp);
                @(negedge clk);
            end
            rready=1; @(negedge clk); rready=0;
            reads=reads+1;
        end
    endtask

    reg [31:0] model[0:63], data;
    integer i,j,k,seed=9321;
    initial begin
        $dumpfile("build/soc.vcd");
        $dumpvars(0,tb);
        repeat(3) @(negedge clk);
        resetn=1;
        wr(M,32'h11223344,15,0,-2,3);
        wr(M,32'haabbccdd,5,0,2,0);
        rd(M,32'h11bb33dd,0,4);
        fork
            wr(G,123,15,0,0,12);
            rd(G+8,gpio_in,0,0);
        join
        fork
            wr(G+4,255,1,0,0,0);
            rd(G,123,0,12);
        join
        if (gpio_out !== 123 || gpio_oe !== 255) $fatal(1,"GPIO");
        wr(G+8,0,15,2,0,0);
        wr(M+1,0,15,2,0,2);
        rd(M,32'h11bb33dd,0,0);
        rd(M+256,0,2,0);
        rd(G+16,0,2,0);
        wr(T+4,1,15,2,1,0);
        wr(0,0,15,3,0,0);
        rd(32'h80000000,0,3,2);

        wr(T,6,15,0,0,0);
        wr(T+8,5,1,0,0,0);
        wait(irq);
        rd(T+8,4,0,0);
        rd(T+12,1,0,0);
        wr(T+12,1,2,0,0,0);
        if (!irq) $fatal(1,"ignored lane");
        wr(T+12,1,1,0,0,0);
        if (irq) $fatal(1,"clear");
        wr(T,20,15,0,0,0);
        wr(T+8,7,1,0,0,0);
        wait(irq);
        wr(T+12,1,1,0,0,0);
        if (irq) $fatal(1,"periodic clear");
        wait(irq);
        wr(T+8,0,1,0,0,0);
        if (irq) $fatal(1,"mask");

        for (i=0;i<64;i=i+1) begin
            model[i]=$random(seed);
            wr(M+4*i,model[i],15,0,0,0);
        end
        for (i=0;i<256;i=i+1) begin
            k=$random(seed)&63;
            data=$random(seed);
            wr(M+4*k,data,i[3:0],0,(i%7)-3,i%4);
            for (j=0;j<4;j=j+1)
                if (i[j]) model[k][8*j+:8]=data[8*j+:8];
            rd(M+4*k,model[k],0,i%5);
        end
        for (i=0;i<64;i=i+1) rd(M+4*i,model[i],0,0);
        if (transfers != reads+writes || waits != 2*(640+6)) $fatal(1,"accounting %d %d",transfers,waits);

        // Abort a write during RAM wait states. No stale response or mutation.
        @(negedge clk); awvalid=1; wvalid=1; awaddr=M; awprot=5;
        wdata=~model[0]; wstrb=15;
        @(negedge clk); awvalid=0; wvalid=0;
        wait(dut.penable && !dut.pready);
        @(negedge clk); resetn=0;
        repeat(2) @(negedge clk);
        resetn=1;
        repeat(5) @(negedge clk);
        if (bvalid || rvalid || irq || gpio_out || gpio_oe) $fatal(1,"reset");
        rd(M,model[0],0,0);
        // A missing W beat must not prevent an unrelated read from finishing.
        // Keep both response channels ready before the requests arrive.
        @(negedge clk);
        bready=1; rready=1;
        awvalid=1; awaddr=G; awprot=5;
        arvalid=1; araddr=G+8; arprot=2;
        @(posedge clk);
        if ({awready,arready} !== 2'b11) $fatal(1,"slots blocked");
        @(negedge clk); awvalid=0; arvalid=0;
        do begin
            @(posedge clk);
            if (bvalid || awready || !wready) $fatal(1,"partial write");
        end while (!rvalid);
        if (rresp !== 0 || rdata !== gpio_in) $fatal(1,"independent read");
        reads=reads+1;
        @(negedge clk); wvalid=1; wdata=32'hdeadcafe; wstrb=4'b1010;
        @(negedge clk); wvalid=0;
        do @(posedge clk); while (!bvalid);
        if (bresp !== 0 || gpio_out !== 32'hde00ca00) $fatal(1,"late W");
        writes=writes+1;
        @(negedge clk); bready=0; rready=0;
        if (bvalid || rvalid) $fatal(1,"response did not retire");
        rd(G,32'hde00ca00,0,0);
        if (transfers != reads+writes) $fatal(1,"duplicate");
        $display("PASS writes=%0d reads=%0d APB completions=%0d wait cycles=%0d",writes,reads,transfers,waits);
        $finish;
    end
    initial #200000 $fatal(1,"timeout");
endmodule
