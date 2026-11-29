@echo off
REM ============================================================================
REM Author         : Magupalli Kamaraju
REM File Name      : run_xsim.bat
REM Description    : Alternate flow for Vivado XSim on Windows (used to produce
REM                  the logs in reports/). Run from the repository root:
REM                    sim\xsim\run_xsim.bat                 (full regression)
REM                    sim\xsim\run_xsim.bat rv_branch_test 5 (one test, seed)
REM Ports          : None (script)
REM Testbench Name : tb_top
REM Simulator      : Questa (primary flow in sim/questa); this script = XSim
REM ============================================================================
setlocal enabledelayedexpansion
set ROOT=%~dp0..\..
set BUILD=%ROOT%\sim\xsim\build
set SEED=%2
if "%SEED%"=="" set SEED=1
if not exist "%BUILD%" mkdir "%BUILD%"
if not exist "%ROOT%\reports\logs" mkdir "%ROOT%\reports\logs"

set FILES=
for /f "usebackq eol=/ tokens=*" %%f in ("%ROOT%\sim\files.f") do set FILES=!FILES! "%ROOT%\%%f"

pushd "%BUILD%"
call xvlog -sv -L uvm -i "%ROOT%\tb" %FILES% > compile.log 2>&1
if errorlevel 1 ( echo compile failed - see %BUILD%\compile.log & popd & exit /b 1 )
call xelab tb_top rv32im_bind -L uvm -timescale 1ns/1ps -s rv_sim > elab.log 2>&1
if errorlevel 1 ( echo elaboration failed - see %BUILD%\elab.log & popd & exit /b 1 )

if "%1"=="" (
  for %%t in (rv_x0_test rv_signed_boundary_test rv_overflow_test rv_branch_test rv_jump_test rv_ldst_align_test rv_imm_sext_test rv_operand_corner_test rv_system_test rv_random_test rv_regression_test) do call :runone %%t
) else (
  call :runone %1
)
popd
exit /b 0

:runone
call xsim rv_sim -runall -testplusarg "UVM_TESTNAME=%1" -sv_seed %SEED% -log "%ROOT%\reports\logs\%1.log" > nul 2>&1
findstr /C:"TEST PASSED" "%ROOT%\reports\logs\%1.log" > nul && (echo PASS  %1) || (echo FAIL  %1)
exit /b 0
