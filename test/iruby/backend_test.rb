module IRubyTest
  class PlainBackendTest < IRubyTest::TestBase
    def setup
      @input_history_size = IRuby::In.size
      @output_history_size = IRuby::Out.size
      @recent_outputs = IRuby::History.const_get(:RECENT_OUTPUTS)
      @saved_recent_outputs = @recent_outputs.dup
      @plainbackend = IRuby::PlainBackend.new
    end

    def teardown
      IRuby::In.slice!(@input_history_size..-1)
      IRuby::Out.slice!(@output_history_size..-1)
      @recent_outputs.replace(@saved_recent_outputs)
      super
    end

    def test_eval_one_plus_two
      assert_equal 3, @plainbackend.eval('1+2', false)
    end

    def test_syntax_error_keeps_history_aligned
      index = IRuby::Out.size
      assert_raise(SyntaxError) { @plainbackend.eval("2+", false) }
      assert_raise(SyntaxError) { @plainbackend.eval("1+", true) }
      assert_equal 3, @plainbackend.eval("1+2", true)

      assert_equal ["1+", "1+2"], IRuby::In[index, 2]
      assert_equal [nil, 3], IRuby::Out[index, 2]
      assert_nil @plainbackend.eval_binding.local_variable_get("_o#{index}")
      assert_equal 3, @plainbackend.eval_binding.local_variable_get("_o#{index + 1}")
    end

    def test_failed_cell_preserves_recent_outputs
      index = IRuby::Out.size
      @plainbackend.eval("40", true)
      @plainbackend.eval("41", true)
      @plainbackend.eval("42", true)

      assert_raise(RuntimeError) { @plainbackend.eval('raise "failed"', true) }
      assert_equal [42, 41, 40], @plainbackend.eval("[_, __, ___]", false)

      assert_equal 43, @plainbackend.eval("43", true)
      assert_equal [43, 42, 41], @plainbackend.eval("[_, __, ___]", false)
      assert_equal [40, 41, 42, nil, 43], IRuby::Out[index, 5]
      assert_nil @plainbackend.eval_binding.local_variable_get("_o#{index + 3}")
      assert_equal 43, @plainbackend.eval_binding.local_variable_get("_o#{index + 4}")
    end

    def test_include_module
      assert_nothing_raised do
        @plainbackend.eval("include Math, Comparable", false)
      end
    end

    def test_complete_req
      assert_includes @plainbackend.complete('req'), 'require'
    end

    def test_complete_2_dot
      assert_includes @plainbackend.complete('2.'), '2.even?'
    end
  end

  class PryBackendTest < IRubyTest::TestBase
    def setup
      @prybackend = IRuby::PryBackend.new
    end

    def test_eval_one_plus_two
      assert_equal 3, @prybackend.eval('1+2', false)
    end

    def test_include_module
      assert_nothing_raised do
        @prybackend.eval("include Math, Comparable", false)
      end
    end

    def test_complete_req
      assert_includes @prybackend.complete('req'), 'require'
    end

    def test_complete_2_dot
      assert_includes @prybackend.complete('2.'), '2.even?'
    end
  end
end
