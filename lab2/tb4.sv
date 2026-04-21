`timescale 1ns/1ps;

interface chnl_intf(input clk, input rstn);
    logic [31:0] ch_data;
    logic        ch_valid;
    logic        ch_ready;
    logic [5:0]  ch_margin;

    clocking drv_ck@(posedge);
        default #1ns input #1ns output;
        input ch_data, ch_valid;
        output ch_ready, ch_margin;
    endclocking
endinterface

package chnl_pkg;
    class chnl_trans;
        int data;
        int id;
        int num;
    endclass : chnl_trans

    class chnl_initiator;
        local string name;
        local int idle_cycles;
        virtual chnl_intf intf;

        function new(string name = "chnl_initiator");
            this.name = name;
            this.idle_cycles = 1;
        endfunction

        function void set_idle_cycles(int n);
            this.idle_cycles = n;
        endfunction

        function void set_name(string s);
            this.name = s;
        endfunction

        function void set_interface(virtual chnl_intf intf);
            if (intf == null)
                $error("interface handle is NULL");
            else
                this.intf = intf;
        endfunction

        task chnl_write(input chnl_trans t);
            @(posedge intf.clk);
            intf.drv_ck.ch_valid <= 1;
            intf.drv_ck.ch_data <= t.data;
            @(negedge intf.clk);
            wait(intf.drv_ck.ch_ready == 1);
            $display("%t: channel [%s] sent data %x",%stime,name,t.data);
            
            repeat(this.idle_cycles) chnl_idle();
        endtask

        task chnl_idle();
            @(posedge intf.clk);
            intf.drv_ck.ch_valid <= 0;
            intf.drv_ck.ch_data <= 0;
        endtask

    endclass : chnl_initiator

    class chnl_generator;
        int id;
        int num;
        chnl_trans t;
        chnl_trans trans[$];

        function new(int n);//初始化
            this.id =n;
            this.num=0;
        endfunction

        function chnl_trans get_trans(int n);//生成数据
            t = new();
            t.id = this.id;
            t.num = this.num;
            t.data = 'h00C0_0000 + (id<<16) + num;

            this.num++;
            this.trans.push_back(t);
            return t;
        endfunction

    endclass:chnl_generator

    class chnl_agent;
        chnl_generator gen;
        chnl_intiator init;//instance init & gen
        local ntrans;//transaction数量
        local virtual chnl_intf vif;

        function new(string name = "chnl_agent", int id = 0, int ntrans = 1);
            this.gen=new(id);
            this.init=new(name);
            this.ntrans=ntrans;
        endfunction
        
        function void set_trans(int n);
            this.trans = n;
        endfunction   

        function void set_interface(virtual chnl_intf vif);
            this.vif=vif;
            init.set_interface(vif);
        endfunction

        task run();
            repeat(ntrans) this.init.chnl_write(this.gen.get_trans());
        endtask

    endclass:chnl_agent


    class chnl_root_test;
        chnl_agent agent[3];//类型是chnl_agent，有三个
        protected string name;
        function new(int ntrans = 100,string name = "chnl_root_test");
            foreach(agent[i])begin
                this.agent[i]=new($sformatf("chnl_agent%0d",i),i,ntrans);
            end
            this.name = name;
            $display("%s instantiated" ,this.name);
        
        endfunction

        task run();
            $display("%s started testing DUT", this.name);
            fork
                agent[0].run();
                agent[1].run();
                agent[2].run();
            join
            $display("%s waiting DUT to finish", this.name);

            fork
                wait(agent[0].intf.ch_margin == 'h20);
                wait(agent[1].intf.ch_margin == 'h20);
                wait(agent[2].intf.ch_margin == 'h20);
            join
            $display("%s finished testing DUT", this.name);

        endtask

        function void set_interface(virtual chnl_intf ch0_vif, virtual chnl_intf ch1_vif, virtual chnl_intf ch2_vif);
            this.agent[0].set_interface(ch0_vif);
            this.agent[1].set_interface(ch1_vif);
            this.agent[2].set_interface(ch2_vif);
        endfunction
    endclass:chnl_root_test

    class chnl_basic_test extends chnl_root_test;
        function new(int ntrans = 200, string name = "chnl_basic_test");
            super.new(ntrans,name);
            foreach(agent[i]) begin
                this.agent[i].init.set_idle_cycles($urandom_range(1,3));
            end
            $display("%s configured objects",this.name);
        endfunction
    endclass:chnl_basic_test

    class chnl_burst_test extends chnl_root_test;
        function new(int ntrans=500, string name = "chnl_burst_test");
            super.new(ntrans,name);
            foreach(agent[i]) begin
                this.agent[i].init.set_idle_cycles(0);
            end
            $display("%s configured objects",this.name);
        endfunction
    endclass

    class chnl_fifo_full_test extends chnl_root_test;
        function new(int ntrans=1_000_000, string name = "chnl_fifo_full_test");
            super.new(ntrans,name);
                foreach(agent[i]) begin
                    this.agent[i].init.set_idle_cycles(0);
                end
                $display("%s configured objects",this.name);
        endfunction

        task run();
            fork: fork_all_run
                repeat(ntrans) agent[0].run();
                repeat(ntrans) agent[1].run();
                repeat(ntrans) agent[2].run();
            join_none

            fork
                wait(agent[0].init.intf.ch_margin ==0);
                wait(agent[1].init.intf.ch_margin ==0);
                wait(agent[2].init.intf.ch_margin ==0);
            join

            disable fork_all_run;
            fork
                agent[0].init.chnl_idle();
                agent[1].init.chnl_idle();
                agent[2].init.chnl_idle();
            join

            fork
                wait(agent[0].init.intf.ch_margin == 'h20);
                wait(agent[1].init.intf.ch_margin == 'h20);
                wait(agent[2].init.intf.ch_margin == 'h20);
            join
        endtask
    endclass:chnl_fifo_full_test
endpackage chnl_pkg

module tb3;
//dut
  logic        clk;
  logic        rstn;
  logic [31:0] mcdt_data;
  logic  [1:0] mcdt_val;
  logic  [1:0] mcdt_id;

  mcdt dut(
     .clk_i       (clk                )
    ,.rstn_i      (rstn               )
    ,.ch0_data_i  (ch0_init.ch_data   )
    ,.ch0_valid_i (ch0_init.ch_valid  )
    ,.ch0_ready_o (ch0_init.ch_ready  )
    ,.ch0_margin_o(ch0_init.ch_margin )
    ,.ch1_data_i  (ch1_init.ch_data   )
    ,.ch1_valid_i (ch1_init.ch_valid  )
    ,.ch1_ready_o (ch1_init.ch_ready  )
    ,.ch1_margin_o(ch1_init.ch_margin )
    ,.ch2_data_i  (ch2_init.ch_data   )
    ,.ch2_valid_i (ch2_init.ch_valid  )
    ,.ch2_ready_o (ch2_init.ch_ready  )
    ,.ch2_margin_o(ch2_init.ch_margin )
    ,.mcdt_data_o (mcdt_data          )
    ,.mcdt_val_o  (mcdt_val           )
    ,.mcdt_id_o   (mcdt_id            )
  );

//clockgen
initial begin
    clk <= 0;
    forever begin
        #5 clk <=! clk;
    end
end

initial begin
    #10 rstn <= 0 ; 
    repeat(10)@(posedge clk);
    rstn <= 1;
end

import chnl_pkg::*;
chnl_intf chnl0_if(.*);
chnl_intf chnl1_if(.*);
chnl_intf chnl2_if(.*);

//test instance
chnl_basic_test basic_test;
chnl_burst_test burst_test;
chnl_fifo_full_test fifo_full_test;

initial begin
    basic_test=new();
    burst_test=new();
    fifo_full_test=new();

//interface
    basic_test.set_interface(chnl0_if,chnl1_if,chnl2_if);
    burst_test.set_interface(chnl0_if,chnl1_if,chnl2_if);
    fifo_full_test.set_interface(chnl0_if,chnl1_if,chnl2_if);

    @(posedge rstn);
    repeat(10) @(posedge clk);

    basic_test.run();
    burst_test.run();
    fifo_full_test.run();
    $display("=====================all of tests have been finished=====================");
    
end


endmodule














