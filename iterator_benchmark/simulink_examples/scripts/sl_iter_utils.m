classdef sl_iter_utils
%SL_ITER_UTILS Reusable helpers to construct clean native-block Simulink
%   For Iterator / While Iterator / Nested Iterator reference models.

methods (Static)
    function m = newModel(name, Ts)
        if bdIsLoaded(name)
            close_system(name, 0);
        end
        m = char(name);
        new_system(m);
        set_param(m, ...
            'SolverType', 'Fixed-step', ...
            'Solver', 'FixedStepDiscrete', ...
            'FixedStep', num2str(Ts, '%.12g'), ...
            'StartTime', '0', ...
            'StopTime', num2str(Ts, '%.12g'), ...
            'SaveOutput', 'on', ...
            'OutputSaveName', 'yout', ...
            'SaveFormat', 'Dataset', ...
            'ReturnWorkspaceOutputs', 'on', ...
            'SignalLogging', 'off', ...
            'AlgebraicLoopMsg', 'error', ...
            'InitInArrayFormatMsg', 'None');
    end

    function saveAndArrange(m, outDir)
        if ~isfolder(outDir), mkdir(outDir); end
        % Arrange subsystems bottom-up so inner loops are tidy first
        subs = find_system(m, 'BlockType', 'SubSystem');
        % Sort by path depth descending
        depths = cellfun(@(s) count(s, '/'), subs);
        [~, ord] = sort(depths, 'descend');
        for k = 1:numel(ord)
            try
                Simulink.BlockDiagram.arrangeSystem(subs{ord(k)}, 'FullLayout', 'true');
            catch
            end
        end
        try
            Simulink.BlockDiagram.arrangeSystem(m, 'FullLayout', 'true');
        catch
        end
        slxPath = fullfile(outDir, [m '.slx']);
        save_system(m, slxPath, 'OverwriteIfChangedOnDisk', true);
    end

    function p = addIn(parent, name, portNum, dt, dims, Ts)
        p = [parent '/' name];
        add_block('simulink/Sources/In1', p, 'Port', num2str(portNum));
        if nargin >= 4 && ~isempty(dt)
            set_param(p, 'OutDataTypeStr', dt);
        end
        if nargin >= 5 && ~isempty(dims)
            set_param(p, 'PortDimensions', num2str(dims));
        end
        if nargin >= 6 && ~isempty(Ts)
            set_param(p, 'SampleTime', num2str(Ts, '%.12g'));
        end
    end

    function p = addOut(parent, name, portNum)
        p = [parent '/' name];
        add_block('simulink/Sinks/Out1', p, 'Port', num2str(portNum));
    end

    function p = addConst(parent, name, valStr, dt)
        p = [parent '/' name];
        add_block('simulink/Sources/Constant', p, ...
            'Value', valStr, ...
            'SampleTime', '-1');
        if nargin >= 4 && ~isempty(dt)
            set_param(p, 'OutDataTypeStr', dt);
        else
            set_param(p, 'OutDataTypeStr', 'double');
        end
    end

    function p = addDTC(parent, name, dt)
        p = [parent '/' name];
        add_block('simulink/Signal Attributes/Data Type Conversion', p, ...
            'OutDataTypeStr', dt);
    end

    function p = addGain(parent, name, kStr)
        p = [parent '/' name];
        add_block('simulink/Math Operations/Gain', p, 'Gain', kStr);
    end

    function p = addSum(parent, name, inputs)
        p = [parent '/' name];
        add_block('simulink/Math Operations/Sum', p, 'Inputs', inputs, 'IconShape', 'rectangular');
    end

    function p = addProd(parent, name, inputs)
        p = [parent '/' name];
        add_block('simulink/Math Operations/Product', p, 'Inputs', inputs);
    end

    function p = addRel(parent, name, op)
        p = [parent '/' name];
        add_block('simulink/Logic and Bit Operations/Relational Operator', p, 'Operator', op);
    end

    function p = addLogic(parent, name, op, nIn)
        p = [parent '/' name];
        add_block('simulink/Logic and Bit Operations/Logical Operator', p, 'Operator', op);
        if nargin >= 4 && ~isempty(nIn)
            set_param(p, 'Inputs', num2str(nIn));
        end
    end

    function p = addSwitch(parent, name, criteria, thresh)
        p = [parent '/' name];
        add_block('simulink/Signal Routing/Switch', p);
        if nargin >= 3 && ~isempty(criteria)
            set_param(p, 'Criteria', criteria);
        else
            set_param(p, 'Criteria', 'u2 ~= 0');
        end
        if nargin >= 4 && ~isempty(thresh)
            set_param(p, 'Threshold', num2str(thresh));
        end
    end

    function p = addMinMax(parent, name, fn, nIn)
        p = [parent '/' name];
        add_block('simulink/Math Operations/MinMax', p, 'Function', fn, 'Inputs', num2str(nIn));
    end

    function p = addMath(parent, name, op)
        p = [parent '/' name];
        add_block('simulink/Math Operations/Math Function', p, 'Operator', op);
    end

    function p = addAbs(parent, name)
        p = [parent '/' name];
        add_block('simulink/Math Operations/Abs', p);
    end

    function p = addSign(parent, name)
        p = [parent '/' name];
        add_block('simulink/Math Operations/Sign', p);
    end

    function p = addTrig(parent, name, op)
        p = [parent '/' name];
        add_block('simulink/Math Operations/Trigonometric Function', p, 'Operator', op);
    end

    function p = addSqrt(parent, name)
        p = [parent '/' name];
        add_block('simulink/Math Operations/Sqrt', p, 'Operator', 'sqrt');
    end

    function p = addSat(parent, name, lo, hi)
        p = [parent '/' name];
        add_block('simulink/Discontinuities/Saturation', p, ...
            'LowerLimit', num2str(lo, '%.12g'), ...
            'UpperLimit', num2str(hi, '%.12g'));
    end

    function p = addSatDyn(parent, name)
        p = [parent '/' name];
        add_block('simulink/Discontinuities/Saturation Dynamic', p);
    end

    function p = addUD(parent, name, icStr)
        p = [parent '/' name];
        add_block('simulink/Discrete/Unit Delay', p, ...
            'InitialCondition', icStr, ...
            'SampleTime', '-1');
    end

    function p = addSel1D(parent, name, width)
        p = [parent '/' name];
        add_block('simulink/Signal Routing/Selector', p, ...
            'NumberOfDimensions', '1', ...
            'IndexMode', 'One-based', ...
            'IndexOptionArray', {'Index vector (port)'}, ...
            'InputPortWidth', num2str(width));
    end

    function p = addAsgn1D(parent, name)
        p = [parent '/' name];
        add_block('simulink/Math Operations/Assignment', p, ...
            'NumberOfDimensions', '1', ...
            'IndexMode', 'One-based', ...
            'OutputInitialize', 'Initialize using input port <Y0>', ...
            'IndexOptionArray', {'Index vector (port)'});
    end

    function [ss, iterBlk] = addForIterSS(parent, name, iterSource, iterLimit, resetStates)
        ss = [parent '/' name];
        add_block('simulink/Ports & Subsystems/For Iterator Subsystem', ss);
        % Remove default In1 / Out1 inside For Iterator Subsystem
        try, delete_line(ss, 'In1/1', 'Out1/1'); catch, end
        try, delete_block([ss '/In1']); catch, end
        try, delete_block([ss '/Out1']); catch, end
        iterBlk = [ss '/For Iterator'];
        set_param(iterBlk, ...
            'ResetStates', resetStates, ...
            'IterationSource', iterSource, ...
            'ShowIterationPort', 'on', ...
            'IndexMode', 'One-based', ...
            'IterationVariableDataType', 'int32');
        if strcmp(iterSource, 'internal')
            set_param(iterBlk, 'IterationLimit', num2str(iterLimit));
        end
    end

    function [ss, iterBlk] = addWhileIterSS(parent, name, loopType, maxIters, resetStates)
        ss = [parent '/' name];
        add_block('simulink/Ports & Subsystems/While Iterator Subsystem', ss);
        % Remove default lines & In1/IC/Out1 inside While Iterator Subsystem
        blks = find_system(ss, 'SearchDepth', 1, 'Type', 'Block');
        lines = find_system(ss, 'SearchDepth', 1, 'FindAll', 'on', 'Type', 'line');
        for k = 1:numel(lines)
            try, delete_line(lines(k)); catch, end
        end
        for k = 1:numel(blks)
            if ~strcmp(blks{k}, ss) && ~endsWith(blks{k}, '/While Iterator')
                try, delete_block(blks{k}); catch, end
            end
        end
        iterBlk = [ss '/While Iterator'];
        set_param(iterBlk, ...
            'WhileBlockType', loopType, ...
            'MaxIters', num2str(maxIters), ...
            'ResetStates', resetStates, ...
            'ShowIterationPort', 'on', ...
            'OutputDataType', 'int32');
    end

    function [curOutBlk, udBlk] = addIterState(ss, tag, iterBlk, initSrcSpec, icStr)
        % Create zero-algebraic-loop iterative register:
        %   On iteration 1 (i == 1): selects initSrcSpec
        %   On iteration i > 1: selects udBlk (previous iteration's next value)
        % Caller connects computed next value into udBlk/1!
        udBlk = sl_iter_utils.addUD(ss, ['UD_' tag], icStr);
        swBlk = sl_iter_utils.addSwitch(ss, ['SwInit_' tag], 'u2 > Threshold', '1');
        sl_iter_utils.conn(ss, udBlk, 1, swBlk, 1);
        sl_iter_utils.conn(ss, iterBlk, 1, swBlk, 2);
        sl_iter_utils.connSpec(ss, initSrcSpec, swBlk, 3);
        curOutBlk = swBlk;
    end

    function conn(parent, srcBlk, srcPort, dstBlk, dstPort)
        srcName = get_param(srcBlk, 'Name');
        dstName = get_param(dstBlk, 'Name');
        add_line(parent, sprintf('%s/%d', srcName, srcPort), ...
            sprintf('%s/%d', dstName, dstPort), 'autorouting', 'on');
    end

    function connSpec(parent, srcSpec, dstBlk, dstPort)
        % srcSpec is {blkPath, portNum}
        sl_iter_utils.conn(parent, srcSpec{1}, srcSpec{2}, dstBlk, dstPort);
    end

    function outBlk = addClip(parent, tag, uSpec, loSpec, hiSpec)
        % Saturation Dynamic port order: 1=up(hi), 2=u, 3=lo
        sat = sl_iter_utils.addSatDyn(parent, ['Clip_' tag]);
        sl_iter_utils.connSpec(parent, hiSpec, sat, 1);
        sl_iter_utils.connSpec(parent, uSpec, sat, 2);
        sl_iter_utils.connSpec(parent, loSpec, sat, 3);
        outBlk = sat;
    end
end
end
