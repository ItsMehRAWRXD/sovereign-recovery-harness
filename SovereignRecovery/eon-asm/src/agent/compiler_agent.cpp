#include "agent/compiler_agent.hpp"
#include <algorithm>

using namespace Agents;

CompilerAgent::CompilerAgent(const std::string& name, IDE_AI::AICoreHybrid* ai_core, IDE_AI::ProjectKnowledgeGraph* pkg)
    : name_(name), ai_core_(ai_core), pkg_(pkg), compilation_active_(true) {
    compilation_thread_ = std::thread(&CompilerAgent::compilation_loop, this);
}

CompilerAgent::~CompilerAgent() {
    compilation_active_ = false;
    if (compilation_thread_.joinable()) {
        compilation_thread_.join();
    }
}

void CompilerAgent::handle_message(const std::string& command, const std::map<std::string, std::string>& payload) {
    if (command == "compile") handle_compile_request(payload);
    else if (command == "compile_with_intent") handle_compile_with_intent(payload);
    else if (command == "optimize") handle_optimize_code(payload);
    else if (command == "analyze") handle_analyze_code(payload);
    else if (command == "explain") handle_explain_compilation(payload);
    else if (command == "get_stats") handle_get_stats(payload);
}

void CompilerAgent::compile_with_intent(const std::string& source_code, const std::string& user_intent) {
    CompilationTask task{source_code, user_intent, std::chrono::steady_clock::now()};
    std::lock_guard<std::mutex> lock(compilation_queue_mutex_);
    compilation_queue_.push(task);
}

CompilationStats CompilerAgent::get_compilation_stats() const {
    std::lock_guard<std::mutex> lock(stats_mutex_);
    return compilation_stats_;
}

void CompilerAgent::handle_compile_request(const std::map<std::string, std::string>& payload) {
    auto it = payload.find("source");
    if (it != payload.end()) {
        compile_with_intent(it->second, "");
    }
}

void CompilerAgent::handle_compile_with_intent(const std::map<std::string, std::string>& payload) {
    auto src = payload.find("source");
    auto intent = payload.find("intent");
    if (src != payload.end() && intent != payload.end()) {
        compile_with_intent(src->second, intent->second);
    }
}

void CompilerAgent::handle_optimize_code(const std::map<std::string, std::string>& payload) {
    (void)payload;
}

void CompilerAgent::handle_analyze_code(const std::map<std::string, std::string>& payload) {
    (void)payload;
}

void CompilerAgent::handle_explain_compilation(const std::map<std::string, std::string>& payload) {
    (void)payload;
}

void CompilerAgent::handle_get_stats(const std::map<std::string, std::string>& payload) {
    (void)payload;
}

CompilationIntent CompilerAgent::analyze_compilation_intent(const std::string& user_intent, const std::string& source_code) {
    (void)source_code;
    CompilationIntent intent;
    intent.primary_goal = user_intent;
    intent.target_platform = "x86_64";
    intent.optimization_level = "O2";
    intent.confidence = 0.85f;
    
    if (user_intent.find("debug") != std::string::npos) {
        intent.optimization_level = "O0";
        intent.specific_requirements.push_back("-g");
    } else if (user_intent.find("release") != std::string::npos) {
        intent.optimization_level = "O3";
        intent.specific_requirements.push_back("-flto");
    } else if (user_intent.find("size") != std::string::npos) {
        intent.optimization_level = "Os";
    }
    
    return intent;
}

std::string CompilerAgent::detect_language(const std::string& source_code) {
    if (source_code.find("#include") != std::string::npos) return "C++";
    if (source_code.find("fn main") != std::string::npos) return "Rust";
    if (source_code.find("def ") != std::string::npos) return "Python";
    return "C";
}

std::string CompilerAgent::determine_target_language(const CompilationIntent& intent) {
    (void)intent;
    return "x86_64-elf";
}

void CompilerAgent::optimize_compilation_settings(CompilationContext& context) {
    if (context.debug_mode) {
        context.compiler_flags["-O"] = "0";
        context.compiler_flags["-g"] = "3";
    }
}

void CompilerAgent::compilation_loop() {
    while (compilation_active_) {
        process_compilation_queue();
        std::this_thread::sleep_for(std::chrono::milliseconds(10));
    }
}

void CompilerAgent::process_compilation_queue() {
    CompilationTask task;
    {
        std::lock_guard<std::mutex> lock(compilation_queue_mutex_);
        if (compilation_queue_.empty()) return;
        task = compilation_queue_.front();
        compilation_queue_.pop();
    }
    
    auto start = std::chrono::steady_clock::now();
    auto intent = analyze_compilation_intent(task.user_intent, task.source_code);
    auto end = std::chrono::steady_clock::now();
    int elapsed = std::chrono::duration_cast<std::chrono::milliseconds>(end - start).count();
    
    update_compilation_stats("success", elapsed);
}

void CompilerAgent::update_compilation_stats(const std::string& result, int compilation_time_ms) {
    std::lock_guard<std::mutex> lock(stats_mutex_);
    compilation_stats_.total_compilations++;
    if (result == "success") {
        compilation_stats_.successful_compilations++;
    } else {
        compilation_stats_.failed_compilations++;
    }
    compilation_stats_.average_compilation_time_ms = 
        (compilation_stats_.average_compilation_time_ms * (compilation_stats_.total_compilations - 1) + compilation_time_ms) 
        / compilation_stats_.total_compilations;
    compilation_stats_.last_compilation = std::chrono::steady_clock::now();
}

void CompilerAgent::update_statistics() {}
