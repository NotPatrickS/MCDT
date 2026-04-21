`timesclae 1ns/1ps

interface chnl_intf(input clk, input rstn);
    logic ch_margin;
    logic ch_ready;
    logic [31:0] ch_data;
    logic ch_valid;

    clocking drv_ck@(posedge clk)
        default input #1ns output #1ns;
        output ch_data, ch_valid;
        input ch_data, ch_valid;
    endclocking    
endinterface

class chnl_trans;
    int data;
    int num;
    int id;
endclass

class chnl_initiator;
	local string name;//local:外部tb不能通过init.name 调用 保护；
	local int idle_cycles;
	virtual chnl_intf intf;//class是软件内存，虚拟指针intf调用接口，没有物理连线
						   //intf是类内成员 作为虚拟指针 调用 chnl_intf是硬件
	function new (string name = "chnl_initiator");//类的构建函数
		this.name = name;
		this.idle_cycles = 1;
	endfunction
	//构建函数创建，"出厂设置"

	//前面用local禁止外部调用name和idlecycles
	//现需要方法合法调用
	function void set_idle_cycles(int n);
		this.idle_cycles = n;
	endfunction
	
	function void set_name(string s);
		this.name = s;
	endfunction
	
	function void set_interface(virtual chnl_intf intf);//intf是函数参数
		if (intf == null)//检查空指针
		$error("interface handle is NULL");
		else
		this.intf=intf;
		//前一个intf是类内成员intf，第二个intf是这里面的函数参数，调用了chnl_intf
		//的物理接口
    endfunction

    //chnl_write()
    task chnl_write(input chnl_trans t);//将chnl_trans命名为t，输入
        @(posedge intf.clk);
        intf.drv_ck.ch_valid <= 1;
        intf.drv_ck.ch_data <= t.data; //t调用
        @(negedge intf.clk);
        wait(intf.drv_ck.ch_ready == 1);
        $display("%t: channel [%s] sent data %x",%stime,name,t.data);
        
        repeat(this.idle_cycles) chnl_idle();
    endtask

    //chnl_idle()
    task chnl_idle();
        @(posedge intf.clk);
        intf.drv_ck.intf.ch_valid <= 0;
        intf.drv_ck.ch_data <= 0;
    endtask
endclass

class chnl_generator;
    chnl_trans trans[$];//动态数组 队列
    int num;
    int id;
    chnl_trans t;//句柄t

    function new(int n);
        this.num = 0;
        this.id  = n;
    endfunction

    function chnl_trans get_trans();
        t = new();//每次用gettrans都是需要一个新的包裹
        t.id = this.id;
        t.num = this.num;
        t.data = 'h00C0_0000 + (this.id<<16) + this.num;

        this.num++;
        this.trans.push_back(t);//动态数组trans，t push进去
        return t;
    endfunction

endclass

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

chnl_intf chnl0_if(.*);
chnl_intf chnl1_if(.*);
chnl_intf chnl2_if(.*);


chnl_generator chnl0_gen, chnl1_gen, chnl2_gen;
chnl_initiator chnl0_init, chnl1_init, chnl2_init;


//3.1 instance class 用构建函数
initial begin
chnl0_init = new("chnl0_init");
chnl1_init = new("chnl1_init");
chnl2_init = new("chnl2_init");

chnl0_gen = new(0);
chnl1_gen = new(1);
chnl2_gen = new(2);

//3.2 接口传递数据 chnl_initiator调用set_interface方法，传递接口
chnl0_init.set_interface(chnl0_if);
chnl1_init.set_interface(chnl1_if);
chnl2_init.set_interface(chnl2_if);



//一下没有变化


    basic_test();
    burst_test();
    fifo_full_test();
    $display("=====================all of tests have been finished=====================");
    $finish();
  end

  // each channel send out 200 data
  // then to finish the test
  task basic_test();
    // verification component initializationi
    chnl0_gen.initialize(0);
    chnl1_gen.initialize(1);
    chnl2_gen.initialize(2);
    chnl0_init.set_name("chnl0_init");
    chnl1_init.set_name("chnl1_init");
    chnl2_init.set_name("chnl2_init");
    chnl0_init.set_idle_cycles($urandom_range(1,3));
    chnl1_init.set_idle_cycles($urandom_range(1,3));
    chnl2_init.set_idle_cycles($urandom_range(1,3));
    $display("basic initialized components");
    wait(rstn == 1'b1);
    repeat(5) @(posedge clk);
    $display("basic_test started testing DUT");
    // Please check the SV book for fork-join basic knowledge
    // and get understood it is for parallel thread running
    fork
      repeat(100) chnl0_init.chnl_write(chnl0_gen.get_data());
      repeat(100) chnl1_init.chnl_write(chnl1_gen.get_data());
      repeat(100) chnl2_init.chnl_write(chnl2_gen.get_data());
    join
    fork
      wait(chnl0_init.intf.ch_margin == 'h20);
      wait(chnl1_init.intf.ch_margin == 'h20);
      wait(chnl2_init.intf.ch_margin == 'h20);
    join
    $display("basic_test finished testing DUT");
  endtask

  // USER TODO 2.1
  // each channel send data with idle_cycles == 0
  // then to finish the test
  task automatic burst_test();
    // verification component initializationi
    chnl0_gen.initialize(0);
    chnl1_gen.initialize(1);
    chnl2_gen.initialize(2);
    chnl0_init.set_name("chnl0_init");
    chnl1_init.set_name("chnl1_init");
    chnl2_init.set_name("chnl2_init");
    chnl0_init.set_idle_cycles(0);
    chnl1_init.set_idle_cycles(0);
    chnl2_init.set_idle_cycles(0);
    $display("basic_test initialized components");
    wait(rstn == 1'b1);
    repeat(5) @(posedge clk);
    $display("basic_test started testing DUT");
    // Please check the SV book for fork-join basic knowledge
    // and get understood it is for parallel thread running
    fork
      begin
        repeat(500) chnl0_init.chnl_write(chnl0_gen.get_data());
        chnl0_init.chnl_idle();
      end
      begin
        repeat(500) chnl1_init.chnl_write(chnl1_gen.get_data());
        chnl1_init.chnl_idle();
      end
      begin
        repeat(500) chnl2_init.chnl_write(chnl2_gen.get_data());
        chnl2_init.chnl_idle();
      end
    join
    fork
      wait(chnl0_init.intf.ch_margin == 'h20);
      wait(chnl1_init.intf.ch_margin == 'h20);
      wait(chnl2_init.intf.ch_margin == 'h20);
    join
    $display("basic_test finished testing DUT");
  endtask

  // USER TODO 2.2
  // The test should be immediately finished when all of channels
  // have been reached fifo full state, but not all reaching
  // fifo full at the same time
  task automatic fifo_full_test();
    // verification component initializationi
    chnl0_gen.initialize(0);
    chnl1_gen.initialize(1);
    chnl2_gen.initialize(2);
    chnl0_init.set_name("chnl0_init");
    chnl1_init.set_name("chnl1_init");
    chnl2_init.set_name("chnl2_init");
    chnl0_init.set_idle_cycles(0);
    chnl1_init.set_idle_cycles(0);
    chnl2_init.set_idle_cycles(0);
    $display("fifo_full_test started testing DUT");
    fork: fork_all_run
      forever chnl0_init.chnl_write(chnl0_gen.get_data());
      forever chnl1_init.chnl_write(chnl1_gen.get_data());
      forever chnl2_init.chnl_write(chnl2_gen.get_data());
    join_none
    $display("fifo_full_test: 3 initiators running now");

    $display("fifo_full_test: waiting 3 channel fifos to be full");
    fork
      wait(chnl0_init.intf.ch_margin == 0);
      wait(chnl1_init.intf.ch_margin == 0);
      wait(chnl2_init.intf.ch_margin == 0);
    join
    $display("fifo_full_test: 3 channel fifos have reached full");

    $display("fifo_full_test: stop 3 initiators running");
    disable fork_all_run;
    $display("fifo_full_test: set and ensure all agents' initiator are idle state");
    fork
      chnl0_init.chnl_idle();
      chnl1_init.chnl_idle();
      chnl2_init.chnl_idle();
    join

    $display("fifo_full_test waiting DUT transfering all of data");
    fork
      wait(chnl0_init.intf.ch_margin == 'h20);
      wait(chnl1_init.intf.ch_margin == 'h20);
      wait(chnl2_init.intf.ch_margin == 'h20);
    join
    $display("fifo_full_test: 3 channel fifos have transfered all data");

    $display("fifo_full_test finished testing DUT");
  endtask
  
endmodule
