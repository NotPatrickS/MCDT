package chnl_pkg1;
    class chnl_trans;
        rand bit[31:0]  data[];//动态数组
        rand int        ch_id; 
        rand int        pkt_id;//该通道的第几个数据包pkg
        rand int        data_nidles;//同一个包内，两个data之间有多少间隔
        rand int        pkt_nidles;//每个包间隔
        bit             rsp;        //响应 是否收到dut反馈【后续在看】
        local static int obj_id = 0;//对象ID，用于唯一标识每个对象【后续在看】

        //1.1 constraint to matching chnl_basic
        constraint cstr{
            data.size inside {[4:8]};
            foreach(data[i]) data[i] == 'hC000_0000 +(this.ch_id <<24)  +   (this.pkt_id<<8) +i;
            soft ch_id ==0;
            soft pkt_id ==0;
            data_nidles inside{(0:2)};
            pkt_nidles  inside{(1:10)};
        };

        function new();
            this.obj_id++;//每次创建一个chnl_trans, obj_id +1
        endfunction

        function chnl_trans clone();
            chnl_trans c =new();//创建一个新的c （chnl_trans类
            c.data = this.data;//此处this对应的这层class chnl_trans
            c.ch_id =this.ch_id;
            c.pkt_id = this.pkt_id;
            c.data_nidles = this.data_nidles;
            c.pkt_nidles = this.pkt_nidles;
            c.rsp = this.rsp;
            return c;
        endfunction
        //如果你直接写 b = a，这只是句柄赋值，a 和 b 指向同一个对象；而 b = a.clone() 才是新建一个内容相同的对象。

        function string sprint();
        string s;
        s = {s, $sformatf("=============================\n")};
        s = {s, $sformatf("chnl_trans object content is as below:\n")};
        s = {s, $sformatf("obj_id = %0d\n", this.obj_id)};
        foreach (data[i]) s = {s, $sformatf("data[%0d] = %08x\n", i, this.data[i])};
        s = {s, $sformatf("ch_id = %0d\n", this.ch_id)};
        s = {s, $sformatf("pkt_id = %0d\n", this.pkt_id)};
        s = {s, $sformatf("data_nidles = %0d\n", this.data_nidles)};
        s = {s, $sformatf("pkt_nidles = %0d\n", this.pkt_nidles)};
        s = {s, $sformatf("rsp = %0d\n", this.rsp)};
        s = {s, $sformatf("=============================\n")};
        endfunction
    endclass:chnl_trans

    class chnl_initiator;
        local string name;
        local virtual chnl_intf intf;
        mailbox #(chnl_trans) req_mb;
        mailbox #(chnl_trans) rsp_mb;

        function new(string name, virtual chnl_intf intf);
            this.name = name;
        endfunction

        function void set_name(string s);
            this.name = s;
        endfunction

        function void set_interface(virtual chnl_intf intf);
            if(intf == NULL)
                $error("Interface is NULL");
            else
                this.intf = intf;
        endfunction

        task run();
            this.drive();
        endtask
        
        task drive() ;
            chnl_trans req,rsp;
            @(posedge intf.rstn)
            forever begin
                this.req_mb.get(req);
                this.chnl_write(req);
                rsp = req.clone();
                rsp.rsp = 1;
                this.rsp_mb.put(rsp);
            end
        endtask

        task chnl_write(input chnl_trans t);
            @(posedge intf.clk);
            intf.drv_ck.ch_valid <= 1;
            intf.drv_ck.ch_data <= t.data;
            @(negedge intf.clk);
            wait(intf.drv_ck.ch_ready == 1);
            $display("%t:channel [%s] sent data %x",%stime,name,t.data);

            repeat(this.idle_cycles) chnl_idle();
        endtask

        task chnl_idle();
            @(posedge intf.clk);
            intf.drv_ck.ch_valid <= 0;
            intf.drv_ck.ch_data <= 0;
        endtask 

    endclass:chnl_initiator

    class chnl_generator;
        int pkt_id;
        int ch_id;
        int ntrans;
        int data_nidles;
        mailbox #(chnl_ntrans) req_mb;
        mailbox #(chnl_ntrans) rsp_mb;

        function new(int ch_id, int ntrans);
            this.ch_id = ch_id;
            this.pkt_id = 0;
            this.ntrans = ntrans;
            this.req_mb = new();
            this.rsp_mb = new();
        endfunction

        task run();
            repeat(ntrans) send_trans();
        endtask

        task send_trans();
            chnl_trans req, rsp;
            req = new();
            assert(req.randomize with {ch_id == local::ch_id; pkt_id == local::pkt_id;})
                //如果不写local::这个带作用域解析运算符的，ch_id会被默认解析req的
                //因此ch_id == local::ch_id的意思是
                //req.ch_id == chnl_generator作用域中的ch_id
                else $fatal("Randomization failed for ch_id %0d pkt_id %0d", local::ch_id, local::pkt_id);
            this.pkt_id++;
            $display(req.sprint());

            this.req_mb.put(req);
            this.rsp_mb.get(rsp);//mailbox类似于队列，put是放入，get是取出是阻塞式取，如果邮箱为空会等待
            $display(rsp.sprint());
            assert(rsp.rsp)
                else $error("[RSPERR] %0t error response received!", $time);
        endtask 
    endclass:chnl_generator

    class chnl_agent;
        chnl_generator gen;
        chnl_initiator init;
        local virtual chnl_intf vif;
        function new(string name = "chnl_agent",int id = 0, int ntrans = 1);
            this.gen = new(id, ntrans);
            this.init= new(name);
        endfunction
        function void set_interface(virtual chnl_intf vif);
            this.vif = vif;
            init.set_interface(vif);
        endfunction
        task run();
            this.init.req_mb = this.gen.req_mb;
            this.init.rsp_mb = this.gen.rsp_mb;
            fork
                gen.run();
                init.run();
            join_any
            //这里加一个$finish()是否合理
        endtask
    endclass chnl_agent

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
            //$finish()原本位置
        endtask


        function void set_interface(virtual chnl_intf ch0_vif, virtual chnl_intf ch1_vif, virtual chnl_intf ch2_vif);
            agent[0].set_interface(ch0_vif);
            agent[1].set_interface(ch1_vif);
            agent[2].set_interface(ch2_vif);
        endfunction
    endclass chnl_root_test;

    class chnl_basic_test extends chnl_root_test;
        function new(int ntrans = 200,string name = "chnl_basic_test");
            super.new(ntrans,name);
        endfunction
    endclass chnl_basic_test;

endpackage

